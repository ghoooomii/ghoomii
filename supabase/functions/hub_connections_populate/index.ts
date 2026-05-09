import { requireGooglePlacesApiKey } from "../_shared/env.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { supabase } from "../_shared/supabase_client.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();
const GOOGLE_DISTANCE_MATRIX_URL = "https://maps.googleapis.com/maps/api/distancematrix/json";
const DISTANCE_MATRIX_BATCH_SIZE = 25;
const MAX_DISTANCE_KM = 2000;

type HubPair = {
  origin_id: string;
  destination_id: string;
  distance_km: number;
};

type HubConnectionRow = {
  origin_hub_id: string;
  destination_hub_id: string;
  travel_time_minutes: number;
  distance_km: number;
  transport_type: string;
};

type HubConnectionsPopulateBody = {
  country?: string;
  force_refresh?: boolean;
};

type DistanceMatrixElement = {
  status?: string;
  duration?: { value?: number };
  distance?: { value?: number };
};

async function getNearbyHubPairs(countryFilter: string | null): Promise<HubPair[]> {
  const { data, error } = await supabase.rpc("get_hub_pairs_within_distance", {
    max_distance_km: MAX_DISTANCE_KM,
    country_filter: countryFilter,
  });

  if (error) throw new Error(`Database read failed: ${error.message}`);
  return (data ?? []) as HubPair[];
}

async function getExistingConnectionPairs(
  pairs: HubPair[],
): Promise<Set<string>> {
  if (pairs.length === 0) return new Set();

  const originIds = [...new Set(pairs.map((p) => p.origin_id))];

  const { data, error } = await supabase
    .from("hub_connections")
    .select("origin_hub_id, destination_hub_id, transport_type")
    .in("origin_hub_id", originIds);

  if (error) throw new Error(`Database read failed: ${error.message}`);

  const existing = new Set<string>();
  for (const row of data ?? []) {
    existing.add(`${row.origin_hub_id}:${row.destination_hub_id}:${row.transport_type}`);
  }
  return existing;
}

async function getHubCoords(
  hubIds: string[],
): Promise<Map<string, { lat: number; lng: number }>> {
  const { data, error } = await supabase
    .from("places")
    .select("id, latitude, longitude")
    .in("id", hubIds);

  if (error) throw new Error(`Database read failed: ${error.message}`);

  const map = new Map<string, { lat: number; lng: number }>();
  for (const row of data ?? []) {
    if (row.latitude != null && row.longitude != null) {
      map.set(row.id as string, { lat: row.latitude as number, lng: row.longitude as number });
    }
  }
  return map;
}

async function batchDistanceMatrix(
  originCoord: { lat: number; lng: number },
  destinations: Array<{ id: string; coord: { lat: number; lng: number } }>,
): Promise<Array<{ id: string; durationSeconds: number | null; distanceMeters: number | null }>> {
  const results: Array<{ id: string; durationSeconds: number | null; distanceMeters: number | null }> = [];

  for (let i = 0; i < destinations.length; i += DISTANCE_MATRIX_BATCH_SIZE) {
    const batch = destinations.slice(i, i + DISTANCE_MATRIX_BATCH_SIZE);
    const destParam = batch.map((d) => `${d.coord.lat},${d.coord.lng}`).join("|");

    const url = new URL(GOOGLE_DISTANCE_MATRIX_URL);
    url.searchParams.set("origins", `${originCoord.lat},${originCoord.lng}`);
    url.searchParams.set("destinations", destParam);
    url.searchParams.set("mode", "driving");
    url.searchParams.set("key", GOOGLE_API_KEY);

    const res = await fetch(url);
    if (!res.ok) throw new Error(`Distance Matrix request failed: ${res.status}`);

    const payload = await res.json() as {
      rows?: Array<{ elements?: DistanceMatrixElement[] }>;
      status?: string;
    };

    const elements = payload.rows?.[0]?.elements ?? [];

    for (let j = 0; j < batch.length; j++) {
      const el = elements[j] as DistanceMatrixElement | undefined;
      if (el?.status === "OK" && el.duration?.value != null && el.distance?.value != null) {
        results.push({
          id: batch[j].id,
          durationSeconds: el.duration.value,
          distanceMeters: el.distance.value,
        });
      } else {
        results.push({ id: batch[j].id, durationSeconds: null, distanceMeters: null });
      }
    }
  }

  return results;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204 });
  }

  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({})) as HubConnectionsPopulateBody;
    const countryFilter = typeof body.country === "string" && body.country.trim().length > 0
      ? body.country.trim()
      : null;
    const forceRefresh = body.force_refresh === true;

    const pairs = await getNearbyHubPairs(countryFilter);

    if (pairs.length === 0) {
      return jsonResponse({ pairs_processed: 0, pairs_inserted: 0, pairs_skipped: 0 });
    }

    const existingConnections = forceRefresh
      ? new Set<string>()
      : await getExistingConnectionPairs(pairs);

    const allHubIds = [...new Set(pairs.flatMap((p) => [p.origin_id, p.destination_id]))];
    const coords = await getHubCoords(allHubIds);

    let pairsProcessed = 0;
    let pairsInserted = 0;
    let pairsSkipped = 0;

    // Group pairs by origin hub for batched Distance Matrix calls
    const byOrigin = new Map<string, HubPair[]>();
    for (const pair of pairs) {
      const key = `${pair.origin_id}:${pair.destination_id}:driving`;
      if (!forceRefresh && existingConnections.has(key)) {
        pairsSkipped++;
        continue;
      }
      if (!byOrigin.has(pair.origin_id)) byOrigin.set(pair.origin_id, []);
      byOrigin.get(pair.origin_id)!.push(pair);
      pairsProcessed++;
    }

    const rowsToInsert: HubConnectionRow[] = [];

    for (const [originId, destPairs] of byOrigin) {
      const originCoord = coords.get(originId);
      if (!originCoord) continue;

      const destinations = destPairs
        .map((p) => {
          const coord = coords.get(p.destination_id);
          return coord ? { id: p.destination_id, coord } : null;
        })
        .filter((d): d is { id: string; coord: { lat: number; lng: number } } => d !== null);

      if (destinations.length === 0) continue;

      const dmResults = await batchDistanceMatrix(originCoord, destinations);

      for (const result of dmResults) {
        if (result.durationSeconds == null || result.distanceMeters == null) continue;

        // Store both directions — A→B already covered by this result, B→A added as separate row
        const travelMinutes = Math.round(result.durationSeconds / 60);
        const distanceKm = result.distanceMeters / 1000;

        rowsToInsert.push({
          origin_hub_id: originId,
          destination_hub_id: result.id,
          travel_time_minutes: travelMinutes,
          distance_km: distanceKm,
          transport_type: "driving",
        });

        // Reverse direction
        rowsToInsert.push({
          origin_hub_id: result.id,
          destination_hub_id: originId,
          travel_time_minutes: travelMinutes,
          distance_km: distanceKm,
          transport_type: "driving",
        });
      }
    }

    if (rowsToInsert.length > 0) {
      const { error } = await supabase
        .from("hub_connections")
        .upsert(rowsToInsert as never, {
          onConflict: "origin_hub_id,destination_hub_id,transport_type",
          ignoreDuplicates: !forceRefresh,
        });

      if (error) throw new Error(`Database write failed: ${error.message}`);

      pairsInserted = rowsToInsert.length / 2; // each pair produces 2 rows
    }

    return jsonResponse({ pairs_processed: pairsProcessed, pairs_inserted: pairsInserted, pairs_skipped: pairsSkipped });
  } catch (err) {
    console.error("hub_connections_populate failed:", err);

    if (err instanceof Error) {
      if (err.message.startsWith("Google ") || err.message.startsWith("Distance Matrix")) {
        return errorResponse("External API error", 502);
      }
      if (err.message.startsWith("Database ")) {
        return errorResponse("Database error", 500);
      }
    }

    return errorResponse("Internal server error", 500);
  }
});
