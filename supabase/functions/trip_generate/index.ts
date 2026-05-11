import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { supabase } from "../_shared/supabase_client.ts";
import { haversineDistance } from "../_shared/geo.ts";
import { scopeWalk } from "./scope_walker.ts";
import { sequenceHubs } from "./hub_sequencer.ts";
import { allocateDays } from "./day_allocator.ts";
import { reorderItinerary } from "./llm_reorder.ts";
import type { SpokeEntry } from "./direction_clusterer.ts";

type TripGenerateBody = {
  root_place_id?: string;
  start_place_id?: string;
  start_latitude?: number;
  start_longitude?: number;
  days?: number;
  travel_month?: number;
  include_place_ids?: string[];
  exclude_place_ids?: string[];
  skip_llm_reorder?: boolean;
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
    const startLat = typeof body.start_latitude === "number" ? body.start_latitude : null;
    const startLon = typeof body.start_longitude === "number" ? body.start_longitude : null;
    const days = typeof body.days === "number" ? body.days : null;

    const hasPlaceId = startPlaceId !== null && startPlaceId.length > 0;
    const hasCoords = startLat !== null && startLon !== null;

    if (!rootPlaceId) return errorResponse("root_place_id is required", 400);
    if (!hasPlaceId && !hasCoords) {
      return errorResponse("start_place_id or start_latitude + start_longitude is required", 400);
    }
    if (days === null || !Number.isInteger(days) || days < 1 || days > 30) {
      return errorResponse("days must be an integer between 1 and 30", 400);
    }

    const travelMonth =
      typeof body.travel_month === "number" &&
      Number.isInteger(body.travel_month) &&
      body.travel_month >= 1 &&
      body.travel_month <= 12
        ? body.travel_month
        : null;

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
    const skipLlmReorder = body.skip_llm_reorder === true;

    // Query 1+2: walk scope → T1 hub cities; fetch destination name in parallel
    const [hubs, rootNameResult] = await Promise.all([
      scopeWalk(rootPlaceId),
      supabase.from("places").select("name").eq("id", rootPlaceId).maybeSingle(),
    ]);
    const destinationName = rootNameResult.data?.name ?? "";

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

    // Query 4: batch fetch spoke place details (coords + names + best_months)
    const placeDetailMap = new Map<string, { name: string; latitude: number | null; longitude: number | null; best_months: number[]; closed_months: number[]; is_manually_closed: boolean }>();
    if (spokeIds.length > 0) {
      const { data: placesData, error: placesError } = await supabase
        .from("places")
        .select("id, name, latitude, longitude, best_months, closed_months, is_manually_closed")
        .in("id", spokeIds);

      if (placesError) throw new Error(`Database read failed: ${placesError.message}`);

      for (const p of (placesData ?? [])) {
        placeDetailMap.set(p.id, {
          name: p.name,
          latitude: p.latitude,
          longitude: p.longitude,
          best_months: (p.best_months as number[] | null) ?? [],
          closed_months: (p.closed_months as number[] | null) ?? [],
          is_manually_closed: (p.is_manually_closed as boolean | null) ?? false,
        });
      }
    }

    // Build hub → spokes map with two-pass deduplication:
    // Pass 1: dedup by spoke_place_id per hub (same place via multiple transport modes)
    // Pass 2: dedup by proximity 300m (same physical place stored as different DB rows)
    const hubSpokesRaw = new Map<string, Map<string, SpokeEntry>>();
    for (const row of (spokesData ?? [])) {
      const place = placeDetailMap.get(row.spoke_place_id);
      if (!place) continue;
      if (!hubSpokesRaw.has(row.hub_place_id)) hubSpokesRaw.set(row.hub_place_id, new Map());
      const byId = hubSpokesRaw.get(row.hub_place_id)!;
      const existing = byId.get(row.spoke_place_id);
      if (!existing || row.travel_time_seconds < existing.travel_time_seconds) {
        byId.set(row.spoke_place_id, {
          id: row.spoke_place_id,
          name: place.name,
          tier: row.tier,
          travel_time_seconds: row.travel_time_seconds,
          distance_km: row.distance_km,
          latitude: place.latitude,
          longitude: place.longitude,
          best_months: place.best_months,
          closed_months: place.closed_months,
          is_manually_closed: place.is_manually_closed,
        });
      }
    }

    // Pass 1 (ID dedup) is the only dedup — same place_id via multiple transport modes.
    // Name-based dedup was removed: common names like "Mall Road" or "Gandhi Park" appear
    // in multiple cities and would incorrectly collapse distinct places.
    const hubSpokesMap = new Map<string, SpokeEntry[]>();
    for (const [hubId, byId] of hubSpokesRaw) {
      hubSpokesMap.set(hubId, [...byId.values()]);
    }

    // Inject any includeIds not yet in hub_spokes (e.g. race condition from search_places,
    // or place has no tier so linkSpokeToNearestHub skipped it).
    const allSpokeIds = new Set([...hubSpokesMap.values()].flatMap((s) => s.map((e) => e.id)));
    const missingIncludeIds = [...includeIds].filter((id) => !allSpokeIds.has(id));
    if (missingIncludeIds.length > 0) {
      const { data: missingPlaces } = await supabase
        .from("places")
        .select("id, name, latitude, longitude, best_months, closed_months, is_manually_closed, tier")
        .in("id", missingIncludeIds);

      for (const place of (missingPlaces ?? [])) {
        if (place.latitude == null || place.longitude == null) continue;
        const nearestHub = hubs.reduce<{ hub: typeof hubs[number]; dist: number } | null>((best, hub) => {
          if (hub.latitude == null || hub.longitude == null) return best;
          const dist = haversineDistance(place.latitude!, place.longitude!, hub.latitude!, hub.longitude!);
          return (!best || dist < best.dist) ? { hub, dist } : best;
        }, null);
        if (!nearestHub) continue;
        const entry: SpokeEntry = {
          id: place.id,
          name: place.name,
          tier: (place.tier === 2 || place.tier === 3) ? place.tier : 3,
          travel_time_seconds: Math.round((nearestHub.dist / 40) * 3600),
          distance_km: nearestHub.dist,
          latitude: place.latitude,
          longitude: place.longitude,
          best_months: (place.best_months as number[] | null) ?? [],
          closed_months: (place.closed_months as number[] | null) ?? [],
          is_manually_closed: (place.is_manually_closed as boolean | null) ?? false,
        };
        const existing = hubSpokesMap.get(nearestHub.hub.id) ?? [];
        hubSpokesMap.set(nearestHub.hub.id, [...existing, entry]);
      }
    }

    // Resolve start hub and Day 1 origin location.
    // GPS path: coords provided directly — find nearest hub, use coords as Day 1 origin.
    // Place path: if start_place_id is a hub, use it directly; if a spoke/hotel, PostGIS-find nearest hub.
    let resolvedStartId: string;
    let startLocation: { latitude: number; longitude: number } | null = null;

    if (hasCoords) {
      startLocation = { latitude: startLat!, longitude: startLon! };
      const { data: nearestId } = await supabase.rpc("nearest_hub_to_coords", {
        start_lat: startLat,
        start_lon: startLon,
        hub_ids: hubIds,
      });
      resolvedStartId = nearestId ?? hubIds[0];
    } else if (hubIds.includes(startPlaceId!)) {
      resolvedStartId = startPlaceId!;
    } else {
      const [startPlaceResult, nearestHubResult] = await Promise.all([
        supabase.from("places").select("latitude, longitude").eq("id", startPlaceId!).maybeSingle(),
        supabase.rpc("nearest_hub_to_place", { start_place_id: startPlaceId, hub_ids: hubIds }),
      ]);
      if (startPlaceResult.data?.latitude != null && startPlaceResult.data?.longitude != null) {
        startLocation = { latitude: startPlaceResult.data.latitude, longitude: startPlaceResult.data.longitude };
      }
      resolvedStartId = nearestHubResult.data ?? hubIds[0];
    }

    // Query 5: sequence hubs (hub_connections fetched inside sequenceHubs)
    const { ordered, interHubSeconds } = await sequenceHubs(hubs, resolvedStartId);

    // Day 1 entry fee: if the user's start location is far from the first hub (> 45 min
    // at 40 km/h), deduct that dead-time from Day 1's budget so the first day isn't over-scheduled.
    let day1EntryFeeSeconds = 0;
    if (startLocation !== null && ordered.length > 0) {
      const firstHub = ordered[0];
      if (firstHub.latitude != null && firstHub.longitude != null) {
        const distKm = haversineDistance(
          startLocation.latitude, startLocation.longitude,
          firstHub.latitude, firstHub.longitude,
        );
        const estimated = Math.round((distKm / 40) * 3600);
        if (estimated > 2700) day1EntryFeeSeconds = estimated;
      }
    }

    // Allocate days
    const allocated = allocateDays({
      orderedHubs: ordered,
      hubSpokes: hubSpokesMap,
      interHubSeconds,
      days,
      travelMonth,
      includeIds,
      excludeIds,
      startLocation,
      day1EntryFeeSeconds,
    });

    // LLM reorder pass: improves within-day ordering and adds a tip per sightseeing day
    const reorderedDays = skipLlmReorder
      ? allocated.days
      : await reorderItinerary(allocated.days, destinationName);

    return jsonResponse({ days: reorderedDays, unscheduled: allocated.unscheduled });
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
