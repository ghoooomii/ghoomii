import { requireGooglePlacesApiKey } from "./env.ts";
import { classifyHubs } from "./llm.ts";
import { enrichPlaceDetails } from "./place_enrichment.ts";
import { supabase } from "./supabase_client.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();
const GOOGLE_TEXT_SEARCH_URL = "https://maps.googleapis.com/maps/api/place/textsearch/json";
const GOOGLE_PLACE_DETAILS_URL = "https://maps.googleapis.com/maps/api/place/details/json";
const FORCE_REFRESH_COOLDOWN_MS = 6 * 60 * 60 * 1000;
const DISCOVERY_TTL_DAYS = 90;
const MIN_HUBS_FOR_POPULATED = 3;

// "political" and "locality" are intentionally not excluded —
// city results from Google carry those types (e.g. ["locality", "political"]).
// Only exclude true administrative containers and sub-city areas.
const EXCLUDED_HUB_PRIMARY_TYPES = new Set([
  "route",
  "administrative_area_level_1",
  "administrative_area_level_2",
  "administrative_area_level_3",
  "administrative_area_level_4",
  "postal_town",
  "sublocality",
  "country",
]);

type HubDiscoveryStatusRow = {
  status: "pending" | "populated" | "partial" | "failed";
  populated_at: string | null;
  expires_at: string | null;
};

type HubDiscoveryStatusInsert = {
  parent_place_id: string;
  status: "pending" | "populated" | "partial" | "failed";
  hub_count: number;
  error_message: string | null;
  populated_at: string | null;
  expires_at: string | null;
  updated_at: string;
};

type ParentPlace = {
  id: string;
  name: string;
  node_kind: string;
  state: string | null;
  country: string | null;
};

type TextSearchCandidate = {
  place_id: string;
  name: string;
  geometry: { location: { lat: number; lng: number } };
};

export type DiscoveredHub = {
  id: string;
  name: string;
  latitude: number | null;
  longitude: number | null;
};

export type HubDiscoveryResult = {
  status: "populated" | "partial" | "failed" | "cached";
  parentName: string;
  hub_count: number;
  hubs: DiscoveredHub[];
};

async function fetchParentPlace(parentPlaceId: string): Promise<ParentPlace | null> {
  const { data, error } = await supabase
    .from("places")
    .select("id, name, node_kind, state, country")
    .eq("id", parentPlaceId)
    .in("node_kind", ["country", "state"])
    .maybeSingle();

  if (error) throw new Error(`Database read failed: ${error.message}`);
  return data as ParentPlace | null;
}

async function checkDiscoveryCache(
  parentPlaceId: string,
  forceRefresh: boolean,
): Promise<HubDiscoveryStatusRow | null> {
  const { data, error } = await supabase
    .from("hub_discovery_status")
    .select("status, populated_at, expires_at")
    .eq("parent_place_id", parentPlaceId)
    .maybeSingle();

  if (error) throw new Error(`Database read failed: ${error.message}`);
  if (!data) return null;

  const row = data as HubDiscoveryStatusRow;
  const isTerminal = row.status === "populated" || row.status === "partial";
  if (!isTerminal) return null;

  if (forceRefresh && row.populated_at) {
    const age = Date.now() - new Date(row.populated_at).getTime();
    if (age < FORCE_REFRESH_COOLDOWN_MS) return row;
  }

  if (row.expires_at && new Date(row.expires_at).getTime() < Date.now()) return null;

  if (!forceRefresh) return row;

  return null;
}

async function upsertDiscoveryStatus(
  parentPlaceId: string,
  status: HubDiscoveryStatusInsert["status"],
  extras: { hub_count?: number; error_message?: string } = {},
): Promise<void> {
  const isTerminal = status === "populated" || status === "partial";
  const now = new Date().toISOString();
  const expiresAt = isTerminal
    ? new Date(Date.now() + DISCOVERY_TTL_DAYS * 24 * 60 * 60 * 1000).toISOString()
    : null;

  const row: HubDiscoveryStatusInsert = {
    parent_place_id: parentPlaceId,
    status,
    hub_count: extras.hub_count ?? 0,
    error_message: extras.error_message ?? null,
    populated_at: isTerminal ? now : null,
    expires_at: expiresAt,
    updated_at: now,
  };

  const { error } = await supabase
    .from("hub_discovery_status")
    .upsert(row as never, { onConflict: "parent_place_id" });

  if (error) console.error("Failed to upsert hub_discovery_status:", error.message);
}

async function resolveViaTextSearch(
  cityName: string,
  parentName: string,
  state: string | null,
): Promise<TextSearchCandidate | null> {
  const query = state
    ? `${cityName} city, ${state}, ${parentName}`
    : `${cityName} city, ${parentName}`;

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

  if (!payload.results?.length) return null;

  const match = payload.results.find((r) => {
    if (!r.place_id || !r.geometry?.location?.lat || !r.geometry?.location?.lng) return false;
    const types = r.types ?? [];
    return !types.some((t) => EXCLUDED_HUB_PRIMARY_TYPES.has(t));
  });

  if (!match || !match.place_id || !match.geometry?.location) return null;

  return {
    place_id: match.place_id,
    name: match.name ?? cityName,
    geometry: {
      location: {
        lat: match.geometry.location.lat!,
        lng: match.geometry.location.lng!,
      },
    },
  };
}

async function fetchPlaceDetails(placeId: string): Promise<unknown | null> {
  const url = new URL(GOOGLE_PLACE_DETAILS_URL);
  url.searchParams.set("place_id", placeId);
  url.searchParams.set(
    "fields",
    "place_id,name,formatted_address,address_components,geometry,rating,user_ratings_total,types",
  );
  url.searchParams.set("key", GOOGLE_API_KEY);

  const res = await fetch(url);
  if (!res.ok) throw new Error(`Google Place Details failed: ${res.status}`);

  const payload = await res.json() as { result?: unknown; status?: string };
  if (!payload.result) return null;

  return payload.result;
}

async function upsertHubCity(details: unknown, parentPlaceId: string): Promise<DiscoveredHub | null> {
  const enriched = enrichPlaceDetails(details as Parameters<typeof enrichPlaceDetails>[0]);

  if (!enriched.isValid) {
    console.warn("Skipping invalid hub enrichment:", enriched.issues);
    return null;
  }

  if (enriched.normalized.node_kind !== "city") {
    console.warn(`Skipping non-city result: ${enriched.normalized.name} (${enriched.normalized.node_kind})`);
    return null;
  }

  const row = {
    ...enriched.normalized,
    parent_place_id: parentPlaceId,
    tier: 1,
    is_anchor: true,
    anchor_source: "derived",
    place_class: "city_anchor",
    anchor_city_name: enriched.normalized.name,
  } as never;

  const { data, error } = await supabase
    .from("places")
    .upsert(row, { onConflict: "google_place_id", ignoreDuplicates: false })
    .select("id, name, latitude, longitude")
    .maybeSingle();

  if (error) {
    console.error("Failed to upsert hub city:", error.message);
    return null;
  }

  if (!data) return null;

  return {
    id: data.id as string,
    name: data.name as string,
    latitude: data.latitude as number | null,
    longitude: data.longitude as number | null,
  };
}

export async function discoverHubs(
  parentPlaceId: string,
  forceRefresh: boolean,
): Promise<HubDiscoveryResult> {
  const parent = await fetchParentPlace(parentPlaceId);
  if (!parent) throw new Error(`Parent place not found or not a country/state: ${parentPlaceId}`);

  const cached = await checkDiscoveryCache(parentPlaceId, forceRefresh);
  if (cached) {
    const { data: existingHubs } = await supabase
      .from("places")
      .select("id, name, latitude, longitude")
      .eq("parent_place_id", parentPlaceId)
      .eq("node_kind", "city");

    return {
      status: "cached",
      parentName: parent.name,
      hub_count: existingHubs?.length ?? 0,
      hubs: (existingHubs ?? []) as DiscoveredHub[],
    };
  }

  await upsertDiscoveryStatus(parentPlaceId, "pending");

  let llmHubs;
  try {
    llmHubs = await classifyHubs(
      parent.name,
      parent.node_kind as "country" | "state",
      parent.country ?? parent.name,
    );
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    await upsertDiscoveryStatus(parentPlaceId, "failed", { error_message: msg });
    throw err;
  }

  const discoveredHubs: DiscoveredHub[] = [];

  for (const llmHub of llmHubs) {
    try {
      const candidate = await resolveViaTextSearch(llmHub.name, parent.name, parent.state);
      if (!candidate) {
        console.warn(`Text Search returned no result for: ${llmHub.name}`);
        continue;
      }

      const details = await fetchPlaceDetails(candidate.place_id);
      if (!details) {
        console.warn(`Place Details returned nothing for: ${candidate.place_id}`);
        continue;
      }

      const hub = await upsertHubCity(details, parentPlaceId);
      if (hub) {
        discoveredHubs.push(hub);
      }
    } catch (err) {
      console.warn(`Failed to process hub candidate "${llmHub.name}":`, err instanceof Error ? err.message : err);
    }
  }

  const finalStatus = discoveredHubs.length >= MIN_HUBS_FOR_POPULATED ? "populated" : "partial";
  await upsertDiscoveryStatus(parentPlaceId, finalStatus, { hub_count: discoveredHubs.length });

  return {
    status: finalStatus,
    parentName: parent.name,
    hub_count: discoveredHubs.length,
    hubs: discoveredHubs,
  };
}
