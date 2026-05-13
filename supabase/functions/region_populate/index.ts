import { requireGooglePlacesApiKey } from "../_shared/env.ts";
import { haversineDistance } from "../_shared/geo.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { classifySpokes, type LLMSpoke } from "../_shared/llm.ts";
import { enrichPlaceDetails } from "../_shared/place_enrichment.ts";
import { supabase } from "../_shared/supabase_client.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();
const GOOGLE_TEXT_SEARCH_URL = "https://maps.googleapis.com/maps/api/place/textsearch/json";
const GOOGLE_PLACE_DETAILS_URL = "https://maps.googleapis.com/maps/api/place/details/json";
const GOOGLE_DISTANCE_MATRIX_URL = "https://maps.googleapis.com/maps/api/distancematrix/json";
const GOOGLE_GEOCODING_URL = "https://maps.googleapis.com/maps/api/geocode/json";
const DISTANCE_MATRIX_BATCH_SIZE = 25;
const MIN_SPOKES_FOR_POPULATED = 5;
const FORCE_REFRESH_COOLDOWN_MS = 6 * 60 * 60 * 1000;
const POPULATION_TTL_DAYS = 90;
const DEDUP_RADIUS_KM = 0.5;

type HubPopulationStatusRow = {
  status: "pending" | "populated" | "partial" | "failed";
  populated_at: string | null;
  expires_at: string | null;
};

type HubPopulationStatusInsert = {
  hub_place_id: string;
  status: "pending" | "populated" | "partial" | "failed";
  search_radius_km: number;
  max_travel_time_s: number;
  transport_mode: string;
  spoke_count: number;
  confidence: number | null;
  error_message: string | null;
  populated_at: string | null;
  expires_at: string | null;
  updated_at: string;
};

type RegionPopulateBody = {
  hub_place_id?: string;
  force_refresh?: boolean;
  search_radius_km?: number;
  max_travel_time_s?: number;
  transport_mode?: "driving" | "transit" | "walking";
};

type PopulationConfig = {
  search_radius_km: number;
  max_travel_time_s: number;
  transport_mode: string;
};

type HubPlace = {
  id: string;
  name: string;
  latitude: number;
  longitude: number;
  state: string | null;
  country: string | null;
};

type TextSearchCandidate = {
  place_id: string;
  name: string;
  geometry: { location: { lat: number; lng: number } };
};

type ResolvedCandidate = {
  llmSpoke: LLMSpoke;
  googleData: TextSearchCandidate;
};

type ValidatedCandidate = ResolvedCandidate & {
  travelTimeSeconds: number;
  distanceKm: number;
};

type HubSpokeRow = {
  hub_place_id: string;
  spoke_place_id: string;
  tier: 2 | 3;
  travel_time_seconds: number;
  distance_km: number | null;
  transport_mode: string;
};

const EXCLUDED_SPOKE_PRIMARY_TYPES = new Set([
  "route",
  "administrative_area_level_1",
  "administrative_area_level_2",
  "administrative_area_level_3",
  "administrative_area_level_4",
  "locality",
  "postal_town",
  "sublocality",
  "country",
  "political",
]);

async function fetchHubPlace(hubPlaceId: string): Promise<HubPlace | null> {
  const { data, error } = await supabase
    .from("places")
    .select("id, name, latitude, longitude, state, country")
    .eq("id", hubPlaceId)
    .eq("node_kind", "city")
    .maybeSingle();

  if (error) throw new Error(`Database read failed: ${error.message}`);
  if (!data || data.latitude == null || data.longitude == null) return null;

  return data as HubPlace;
}

// Fix 1 + 3 + 8: cooldown on force_refresh, partial as terminal, TTL expiry
async function checkPopulationCache(hubPlaceId: string, forceRefresh: boolean) {
  const { data, error } = await supabase
    .from("hub_population_status")
    .select("status, populated_at, expires_at")
    .eq("hub_place_id", hubPlaceId)
    .maybeSingle();

  if (error) throw new Error(`Database read failed: ${error.message}`);
  if (!data) return null;

  const row = data as unknown as HubPopulationStatusRow;
  const isTerminal = row.status === "populated" || row.status === "partial";
  if (!isTerminal) return null;

  // Enforce cooldown even if force_refresh=true (abuse prevention)
  if (row.populated_at) {
    const age = Date.now() - new Date(row.populated_at).getTime();
    if (age < FORCE_REFRESH_COOLDOWN_MS) return row;
  }

  if (forceRefresh) return null;

  // TTL check — expired entries re-run
  if (row.expires_at && new Date(row.expires_at) < new Date()) return null;

  return row;
}

async function getExistingSpokes(hubPlaceId: string) {
  const { data, error } = await supabase
    .from("hub_spokes")
    .select(`
      tier,
      travel_time_seconds,
      distance_km,
      transport_mode,
      place:spoke_place_id (
        id,
        name,
        description,
        latitude,
        longitude,
        city,
        state,
        country,
        rating,
        popularity_score,
        google_place_id,
        node_kind,
        place_class,
        primary_type
      )
    `)
    .eq("hub_place_id", hubPlaceId)
    .order("travel_time_seconds", { ascending: true });

  if (error) throw new Error(`Database read failed: ${error.message}`);
  return data ?? [];
}

async function upsertPopulationStatus(
  hubPlaceId: string,
  status: "pending" | "populated" | "partial" | "failed",
  config: PopulationConfig,
  extras: { spoke_count?: number; confidence?: number; error_message?: string } = {},
) {
  const now = new Date().toISOString();
  const isTerminal = status === "populated" || status === "partial";
  const expiresAt = isTerminal
    ? new Date(Date.now() + POPULATION_TTL_DAYS * 24 * 60 * 60 * 1000).toISOString()
    : null;

  const insertRow: HubPopulationStatusInsert = {
    hub_place_id: hubPlaceId,
    status,
    search_radius_km: config.search_radius_km,
    max_travel_time_s: config.max_travel_time_s,
    transport_mode: config.transport_mode,
    spoke_count: extras.spoke_count ?? 0,
    confidence: extras.confidence ?? null,
    error_message: extras.error_message ?? null,
    populated_at: isTerminal ? now : null,
    expires_at: expiresAt,
    updated_at: now,
  };

  const { error } = await supabase
    .from("hub_population_status")
    .upsert(insertRow as never, { onConflict: "hub_place_id" });

  if (error) {
    console.error("hub_population_status upsert failed:", error.message);
  }
}

// Fix 6: validate resolved type is a real attraction, not a road or admin boundary
async function resolveViaTextSearch(
  candidateName: string,
  hubName: string,
  state: string | null,
): Promise<TextSearchCandidate | null> {
  const query = state
    ? `${candidateName} near ${hubName}, ${state}`
    : `${candidateName} near ${hubName}`;

  const url = new URL(GOOGLE_TEXT_SEARCH_URL);
  url.searchParams.set("query", query);
  url.searchParams.set("key", GOOGLE_API_KEY);

  const res = await fetch(url);
  if (!res.ok) throw new Error(`Google Text Search failed: ${res.status}`);

  const payload = await res.json() as {
    results?: Array<{
      place_id?: string;
      name?: string;
      types?: string[];
      geometry?: { location?: { lat?: number; lng?: number } };
    }>;
    status?: string;
  };

  // Pick first result whose primary type is not excluded
  const validResult = payload.results?.find((r) => {
    if (!r.place_id || !r.geometry?.location?.lat || !r.geometry?.location?.lng) return false;
    const primaryType = r.types?.find((t) =>
      !["point_of_interest", "establishment", "geocode"].includes(t)
    );
    return !primaryType || !EXCLUDED_SPOKE_PRIMARY_TYPES.has(primaryType);
  });

  if (!validResult?.place_id || !validResult.name ||
    validResult.geometry?.location?.lat == null ||
    validResult.geometry?.location?.lng == null) {
    return null;
  }

  return {
    place_id: validResult.place_id,
    name: validResult.name,
    geometry: {
      location: {
        lat: validResult.geometry!.location!.lat!,
        lng: validResult.geometry!.location!.lng!,
      },
    },
  };
}

async function resolveViaGeocoding(
  candidateName: string,
  hubName: string,
  state: string | null,
  country: string | null,
): Promise<TextSearchCandidate | null> {
  const address = [candidateName, hubName, state, country].filter(Boolean).join(", ");

  const url = new URL(GOOGLE_GEOCODING_URL);
  url.searchParams.set("address", address);
  url.searchParams.set("key", GOOGLE_API_KEY);

  const res = await fetch(url);
  if (!res.ok) return null;

  const payload = await res.json() as {
    results?: Array<{
      place_id?: string;
      formatted_address?: string;
      types?: string[];
      geometry?: { location?: { lat?: number; lng?: number } };
    }>;
    status?: string;
  };

  const result = payload.results?.[0];
  if (!result?.place_id || !result.geometry?.location?.lat || !result.geometry?.location?.lng) {
    return null;
  }

  const primaryType = result.types?.find((t) =>
    !["point_of_interest", "establishment", "geocode"].includes(t)
  );
  if (primaryType && EXCLUDED_SPOKE_PRIMARY_TYPES.has(primaryType)) return null;

  return {
    place_id: result.place_id,
    name: result.formatted_address?.split(",")[0]?.trim() ?? candidateName,
    geometry: {
      location: {
        lat: result.geometry.location.lat!,
        lng: result.geometry.location.lng!,
      },
    },
  };
}

// Fix 5: deduplicate candidates within 500m of each other, keep first (LLM-ranked)
function deduplicateCandidates(candidates: ResolvedCandidate[]): ResolvedCandidate[] {
  const kept: ResolvedCandidate[] = [];
  for (const candidate of candidates) {
    const isDuplicate = kept.some((k) =>
      haversineDistance(
        k.googleData.geometry.location.lat,
        k.googleData.geometry.location.lng,
        candidate.googleData.geometry.location.lat,
        candidate.googleData.geometry.location.lng,
      ) < DEDUP_RADIUS_KM
    );
    if (!isDuplicate) kept.push(candidate);
    else console.warn(`Deduped "${candidate.googleData.name}" — too close to existing candidate`);
  }
  return kept;
}

type DistanceResult = { duration_seconds: number; distance_km: number } | null;

// Fix 7: transit fallback when driving returns no route (islands, ferry crossings)
async function batchDistanceMatrix(
  origin: { lat: number; lng: number },
  destinations: Array<{ lat: number; lng: number }>,
  mode: string,
): Promise<DistanceResult[]> {
  const results: DistanceResult[] = [];

  for (let i = 0; i < destinations.length; i += DISTANCE_MATRIX_BATCH_SIZE) {
    const batch = destinations.slice(i, i + DISTANCE_MATRIX_BATCH_SIZE);
    const destStr = batch.map((d) => `${d.lat},${d.lng}`).join("|");

    const fetchMatrix = async (travelMode: string) => {
      const url = new URL(GOOGLE_DISTANCE_MATRIX_URL);
      url.searchParams.set("origins", `${origin.lat},${origin.lng}`);
      url.searchParams.set("destinations", destStr);
      url.searchParams.set("mode", travelMode);
      url.searchParams.set("key", GOOGLE_API_KEY);
      const res = await fetch(url);
      if (!res.ok) return null;
      return await res.json() as {
        rows?: Array<{
          elements: Array<{
            status: string;
            duration?: { value: number };
            distance?: { value: number };
          }>;
        }>;
      };
    };

    const payload = await fetchMatrix(mode);
    const elements = payload?.rows?.[0]?.elements ?? [];
    const batchResults: DistanceResult[] = [];

    for (let j = 0; j < batch.length; j++) {
      const el = elements[j];
      if (el?.status === "OK" && el.duration) {
        batchResults.push({
          duration_seconds: el.duration.value,
          distance_km: (el.distance?.value ?? 0) / 1000,
        });
      } else {
        // Driving returned no route — try transit (handles ferries, islands)
        batchResults.push(null);
      }
    }

    // For any nulls, retry with transit mode
    const nullIndices = batchResults
      .map((r, i) => r === null ? i : -1)
      .filter((i) => i !== -1);

    if (nullIndices.length > 0 && mode !== "transit") {
      const transitDests = nullIndices.map((i) => batch[i]);
      const transitDestStr = transitDests.map((d) => `${d.lat},${d.lng}`).join("|");
      const tUrl = new URL(GOOGLE_DISTANCE_MATRIX_URL);
      tUrl.searchParams.set("origins", `${origin.lat},${origin.lng}`);
      tUrl.searchParams.set("destinations", transitDestStr);
      tUrl.searchParams.set("mode", "transit");
      tUrl.searchParams.set("key", GOOGLE_API_KEY);
      const tRes = await fetch(tUrl);
      if (tRes.ok) {
        const tPayload = await tRes.json() as typeof payload;
        const tElements = tPayload?.rows?.[0]?.elements ?? [];
        nullIndices.forEach((origIdx, tIdx) => {
          const te = tElements[tIdx];
          if (te?.status === "OK" && te.duration) {
            batchResults[origIdx] = {
              duration_seconds: te.duration.value,
              distance_km: (te.distance?.value ?? 0) / 1000,
            };
          }
        });
      }
    }

    results.push(...batchResults);
  }

  return results;
}

async function fetchPlaceDetails(placeId: string) {
  const url = new URL(GOOGLE_PLACE_DETAILS_URL);
  url.searchParams.set("place_id", placeId);
  url.searchParams.set(
    "fields",
    "place_id,name,formatted_address,address_components,geometry,rating,user_ratings_total,types,photos",
  );
  url.searchParams.set("key", GOOGLE_API_KEY);

  const res = await fetch(url);
  if (!res.ok) return null;

  const payload = await res.json() as { result?: unknown; status?: string };
  return payload.result ?? null;
}

function isSpokeEligible(enriched: ReturnType<typeof enrichPlaceDetails>): boolean {
  if (enriched.normalized.node_kind !== "place") return false;
  if (
    enriched.normalized.primary_type &&
    EXCLUDED_SPOKE_PRIMARY_TYPES.has(enriched.normalized.primary_type)
  ) return false;
  return true;
}

async function upsertSpokePlace(details: unknown, bestMonths: number[], closedMonths: number[]): Promise<string | null> {
  const enriched = enrichPlaceDetails(details as Parameters<typeof enrichPlaceDetails>[0]);

  if (!isSpokeEligible(enriched)) {
    console.warn(`Skipping ineligible spoke: ${enriched.normalized.name} (${enriched.normalized.node_kind}, ${enriched.normalized.primary_type})`);
    return null;
  }

  const { data, error } = await supabase
    .from("places")
    .upsert({ ...enriched.normalized, best_months: bestMonths, closed_months: closedMonths } as never, {
      onConflict: "google_place_id",
      ignoreDuplicates: false,
    })
    .select("id")
    .maybeSingle();

  if (error) {
    console.error("Spoke place upsert failed:", error.message);
    return null;
  }

  return (data as { id: string } | null)?.id ?? null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  let body: RegionPopulateBody;
  try {
    body = await req.json();
  } catch {
    return errorResponse("Invalid JSON body", 400);
  }

  const hubPlaceId = body.hub_place_id?.trim();
  if (!hubPlaceId) return errorResponse("hub_place_id required", 400);

  const config: PopulationConfig = {
    search_radius_km: body.search_radius_km ?? 150,
    max_travel_time_s: body.max_travel_time_s ?? 14400,
    transport_mode: body.transport_mode ?? "driving",
  };

  try {
    const hub = await fetchHubPlace(hubPlaceId);
    if (!hub) return errorResponse("Hub not found or missing coordinates", 404);

    const cached = await checkPopulationCache(hubPlaceId, body.force_refresh ?? false);
    if (cached) {
      const spokes = await getExistingSpokes(hubPlaceId);
      return jsonResponse({ status: "cached", hub: hub.name, spokes });
    }

    await upsertPopulationStatus(hubPlaceId, "pending", config);

    let candidates: LLMSpoke[];
    try {
      candidates = await classifySpokes(hub.name, hub.country ?? "India", hub.state);
    } catch (err) {
      const msg = err instanceof Error ? err.message : "LLM unavailable";
      await upsertPopulationStatus(hubPlaceId, "failed", config, { error_message: msg });
      return errorResponse("LLM classification failed", 502);
    }

    // Google Text Search → resolve each candidate, filter excluded types
    const resolvedRaw = (
      await Promise.all(
        candidates.map(async (llmSpoke) => {
          try {
            const googleData =
              await resolveViaTextSearch(llmSpoke.name, hub.name, hub.state) ??
              await resolveViaGeocoding(llmSpoke.name, hub.name, hub.state, hub.country);
            if (!googleData) {
              console.warn(`Could not resolve "${llmSpoke.name}" via Text Search or Geocoding`);
              return null;
            }
            return { llmSpoke, googleData };
          } catch (err) {
            console.warn(`Resolution failed for "${llmSpoke.name}":`, err instanceof Error ? err.message : err);
            return null;
          }
        }),
      )
    ).filter((r): r is ResolvedCandidate => r !== null);

    // Fix 5: deduplicate by proximity
    const resolved = deduplicateCandidates(resolvedRaw);

    if (resolved.length === 0) {
      await upsertPopulationStatus(hubPlaceId, "failed", config, {
        error_message: "No candidates resolved via Google Places",
      });
      return errorResponse("No candidates could be resolved", 502);
    }

    // Distance Matrix with transit fallback
    const destinations = resolved.map((r) => r.googleData.geometry.location);
    const travelTimes = await batchDistanceMatrix(
      { lat: hub.latitude, lng: hub.longitude },
      destinations,
      config.transport_mode,
    );

    const survivors: ValidatedCandidate[] = resolved
      .map((r, i) => {
        const tt = travelTimes[i];
        if (!tt || tt.duration_seconds > config.max_travel_time_s) return null;
        return { ...r, travelTimeSeconds: tt.duration_seconds, distanceKm: tt.distance_km };
      })
      .filter((r): r is ValidatedCandidate => r !== null);

    const spokeRows: HubSpokeRow[] = [];

    await Promise.all(
      survivors.map(async (survivor) => {
        try {
          const details = await fetchPlaceDetails(survivor.googleData.place_id);
          if (!details) return;

          const spokeId = await upsertSpokePlace(details, survivor.llmSpoke.best_months, survivor.llmSpoke.closed_months);
          if (!spokeId) return;

          spokeRows.push({
            hub_place_id: hubPlaceId,
            spoke_place_id: spokeId,
            tier: survivor.llmSpoke.tier,
            travel_time_seconds: survivor.travelTimeSeconds,
            distance_km: survivor.distanceKm,
            transport_mode: config.transport_mode,
          });
        } catch (err) {
          console.error(`Spoke save failed for "${survivor.googleData.name}":`, err instanceof Error ? err.message : err);
        }
      }),
    );

    if (spokeRows.length > 0) {
      const { error } = await supabase
        .from("hub_spokes")
        .upsert(spokeRows as never, {
          onConflict: "hub_place_id,spoke_place_id,transport_mode",
          ignoreDuplicates: false,
        });

      if (error) throw new Error(`Database write failed: ${error.message}`);
    }

    const finalStatus = spokeRows.length >= MIN_SPOKES_FOR_POPULATED ? "populated" : "partial";
    const confidence = Math.min(spokeRows.length / Math.max(candidates.length, 1), 1);

    await upsertPopulationStatus(hubPlaceId, finalStatus, config, {
      spoke_count: spokeRows.length,
      confidence,
    });

    const spokes = await getExistingSpokes(hubPlaceId);
    return jsonResponse({ status: finalStatus, hub: hub.name, spokes });
  } catch (err) {
    console.error("region_populate failed:", err);
    await upsertPopulationStatus(hubPlaceId, "failed", config, {
      error_message: err instanceof Error ? err.message : "Unknown error",
    }).catch(() => {});

    if (err instanceof Error) {
      if (err.message.startsWith("Google ")) return errorResponse("External API error", 502);
      if (err.message.startsWith("Database ")) return errorResponse("Database error", 500);
    }

    return errorResponse("Internal server error", 500);
  }
});
