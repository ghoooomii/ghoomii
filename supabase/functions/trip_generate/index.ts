import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { supabase } from "../_shared/supabase_client.ts";
import { scopeWalk } from "./scope_walker.ts";
import { sequenceHubs } from "./hub_sequencer.ts";
import { allocateDays } from "./day_allocator.ts";
import type { SpokeEntry } from "./direction_clusterer.ts";

type TripGenerateBody = {
  root_place_id?: string;
  start_place_id?: string;
  days?: number;
  include_place_ids?: string[];
  exclude_place_ids?: string[];
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204 });
  }

  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({})) as TripGenerateBody;

    const rootPlaceId = typeof body.root_place_id === "string" ? body.root_place_id.trim() : null;
    const startPlaceId = typeof body.start_place_id === "string" ? body.start_place_id.trim() : null;
    const days = typeof body.days === "number" ? body.days : null;

    if (!rootPlaceId) return errorResponse("root_place_id is required", 400);
    if (!startPlaceId) return errorResponse("start_place_id is required", 400);
    if (days === null || !Number.isInteger(days) || days < 1 || days > 30) {
      return errorResponse("days must be an integer between 1 and 30", 400);
    }

    const includeIds = new Set<string>(
      Array.isArray(body.include_place_ids)
        ? body.include_place_ids.filter((x) => typeof x === "string")
        : [],
    );
    const excludeIds = new Set<string>(
      Array.isArray(body.exclude_place_ids)
        ? body.exclude_place_ids.filter((x) => typeof x === "string")
        : [],
    );

    // Query 1+2: walk scope → T1 hub cities
    const hubs = await scopeWalk(rootPlaceId);
    if (hubs.length === 0) {
      return jsonResponse({ days: [], unscheduled: [] });
    }

    const hubIds = hubs.map((h) => h.id);

    // Query 3: batch fetch hub_spokes for all hub IDs
    const { data: spokesData, error: spokesError } = await supabase
      .from("hub_spokes")
      .select("hub_place_id, spoke_place_id, tier, travel_time_seconds, distance_km")
      .in("hub_place_id", hubIds);

    if (spokesError) throw new Error(`Database read failed: ${spokesError.message}`);

    const spokeIds = [...new Set((spokesData ?? []).map((s) => s.spoke_place_id))];

    // Query 4: batch fetch spoke place details (coords + names)
    const placeDetailMap = new Map<string, { name: string; latitude: number | null; longitude: number | null }>();
    if (spokeIds.length > 0) {
      const { data: placesData, error: placesError } = await supabase
        .from("places")
        .select("id, name, latitude, longitude")
        .in("id", spokeIds);

      if (placesError) throw new Error(`Database read failed: ${placesError.message}`);

      for (const p of (placesData ?? [])) {
        placeDetailMap.set(p.id, { name: p.name, latitude: p.latitude, longitude: p.longitude });
      }
    }

    // Build hub → spokes map
    const hubSpokesMap = new Map<string, SpokeEntry[]>();
    for (const row of (spokesData ?? [])) {
      const place = placeDetailMap.get(row.spoke_place_id);
      if (!place) continue;
      const entry: SpokeEntry = {
        id: row.spoke_place_id,
        name: place.name,
        tier: row.tier,
        travel_time_seconds: row.travel_time_seconds,
        distance_km: row.distance_km,
        latitude: place.latitude,
        longitude: place.longitude,
      };
      if (!hubSpokesMap.has(row.hub_place_id)) hubSpokesMap.set(row.hub_place_id, []);
      hubSpokesMap.get(row.hub_place_id)!.push(entry);
    }

    // Query 5: sequence hubs (hub_connections fetched inside sequenceHubs)
    const { ordered, interHubMinutes } = await sequenceHubs(hubs, startPlaceId);

    // Allocate days
    const result = allocateDays({
      orderedHubs: ordered,
      hubSpokes: hubSpokesMap,
      interHubMinutes,
      days,
      includeIds,
      excludeIds,
    });

    return jsonResponse(result);
  } catch (err) {
    console.error("trip_generate failed:", err);

    if (err instanceof Error) {
      if (err.message === "root_place_id not found") {
        return errorResponse("root_place_id not found", 404);
      }
      if (err.message.startsWith("Database ")) {
        return errorResponse("Database error", 500);
      }
    }

    return errorResponse("Internal server error", 500);
  }
});
