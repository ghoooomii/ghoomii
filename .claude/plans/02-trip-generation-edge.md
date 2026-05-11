Implementation Plan: trip_generate Edge Function

Context

Ghoomii's knowledge graph is seeded (places, hub_spokes, hub_connections). trip_generate reads from that data to produce a structured day-by-day itinerary. No new
migrations needed — this is a pure read function with one shared helper addition.

Spec: .claude/specs/02-trip-generation-edge.md
Branch: feature/trip-generation-edge

---

Files to Create / Modify

┌─────────────────────────────────────────────────────────┬─────────────────────────────────────────┐
│ File │ Action │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/\_shared/geo.ts │ Add bearingDeg() at bottom │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/index.ts │ Create — handler + orchestration │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/scope_walker.ts │ Create — root → T1 hubs │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/hub_sequencer.ts │ Create — greedy NN ordering │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/direction_clusterer.ts │ Create — N/E/S/W quadrant grouping │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/nearest_neighbor.ts │ Create — within-cluster ordering │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/functions/trip_generate/day_allocator.ts │ Create — day budget + transit injection │
├─────────────────────────────────────────────────────────┼─────────────────────────────────────────┤
│ supabase/config.toml │ Add [functions.trip_generate] block │
└─────────────────────────────────────────────────────────┴─────────────────────────────────────────┘

---

Step 1 — Add bearingDeg() to \_shared/geo.ts

Append to end of file. Pure function, no imports needed.

export function bearingDeg(lat1: number, lon1: number, lat2: number, lon2: number): number {
const lat1R = lat1 _ Math.PI / 180;
const lat2R = lat2 _ Math.PI / 180;
const dLon = (lon2 - lon1) _ Math.PI / 180;
const y = Math.sin(dLon) _ Math.cos(lat2R);
const x = Math.cos(lat1R) _ Math.sin(lat2R) - Math.sin(lat1R) _ Math.cos(lat2R) _ Math.cos(dLon);
return (Math.atan2(y, x) _ 180 / Math.PI + 360) % 360; // 0–360°, clockwise from N
}

---

Step 2 — scope_walker.ts

Purpose: Given root_place_id, return all T1 hub cities under it (with coordinates).

DB queries:

1.  Fetch root place: supabase.from("places").select("id, name, node_kind").eq("id", rootId).maybeSingle()
2.  If node_kind = "city": return [rootPlace] directly
3.  If node_kind = "state": SELECT id, name, latitude, longitude FROM places WHERE parent_place_id = rootId AND node_kind = 'city'
4.  If node_kind = "country":

- Fetch states: WHERE parent_place_id = rootId AND node_kind = 'state'
- For each state, fetch cities: WHERE parent_place_id = stateId AND node_kind = 'city'
- Use Promise.all() for parallel state→city fetches; flatten results

Returns: HubPlace[] — { id, name, latitude, longitude }

Error cases: root not found → throw "root_place_id not found" (caught in index.ts → 404)

---

Step 3 — hub_sequencer.ts

Purpose: Order hub cities by greedy nearest-neighbor from start_place_id.

DB query (one call):
supabase.from("hub_connections")
.select("origin_hub_id, destination_hub_id, travel_time_minutes")
.in("origin_hub_id", hubIds)
.in("destination_hub_id", hubIds)

Algorithm:

1.  Build Map<string, Map<string, number>> — origin → destination → travel_time_minutes
2.  current = start_place_id; unvisited = Set(all hub IDs)
3.  Loop: find unvisited hub with smallest travel_time_minutes from current

- If no connection exists for a pair, treat as Infinity (it goes last)

4.  Append ordered hub + store interHubMinutes to destination
5.  Return: { ordered: HubPlace[], interHubMinutes: Map<string, number> } — the minutes map key is destination hub ID

---

Step 4 — direction_clusterer.ts

Purpose: Split a hub's spokes into N/E/S/W compass quadrants.

Inputs: hub {latitude, longitude}, spokes array with coordinates
Uses: bearingDeg() from \_shared/geo.ts

Quadrant assignment:

- N: bearing 315–360 or 0–45
- E: bearing 45–135
- S: bearing 135–225
- W: bearing 225–315

Spokes missing coordinates → place in nearest quadrant by travel_time_seconds proximity, or put in unscheduled with reason: "unreachable".

Returns: Map<"N"|"E"|"S"|"W", SpokeEntry[]> — only non-empty quadrants present.

---

Step 5 — nearest_neighbor.ts

Purpose: Sort spokes within a quadrant cluster: hub → nearest → next → next.

Inputs: hub coords, spoke list
Metric: travel_time_seconds (already stored — proxy for travel cost, avoids second computation)

Algorithm:

1.  current = hub; remaining = [...spokes]
2.  Loop: pick spoke with min travel_time_seconds from current (use spoke's own travel_time_seconds as distance from hub — it's origin-referenced, not
    chain-referenced)
3.  Actually for "nearest from current position" we need coordinates. Use haversineDistance() from \_shared/geo.ts to find the nearest unvisited spoke from the current
    position.
4.  Return ordered array.

Note: travel_time_seconds in hub_spokes is always relative to the hub, not a chain distance. For within-cluster ordering we use haversineDistance(currentLat,
currentLon, spokeLat, spokeLon) to find the physically nearest unvisited place from the current stop.

---

Step 6 — day_allocator.ts

Purpose: Assign spokes to numbered days. Inject transit days. Respect days limit.

Inputs:

- orderedHubs: HubPlace[]
- hubSpokes: Map<string, SpokeEntry[]> (hub_id → spokes, already T2-first sorted)
- interHubMinutes: Map<string, number> (destination hub_id → travel minutes from previous hub)
- days: number (total trip length)
- includeIds: Set<string>
- excludeIds: Set<string>

Algorithm:
dayIndex = 1
unscheduled = []

for i, hub in orderedHubs:
// Transit day injection (before this hub if coming from previous)
if i > 0 && interHubMinutes.get(hub.id) > 240:
push transit day (is_transit: true, empty places)
dayIndex++
if dayIndex > days: break

// Get spokes for this hub, apply exclude filter
spokes = hubSpokes.get(hub.id).filter(s => !excludeIds.has(s.id))
forceSpokes = spokes.filter(s => includeIds.has(s.id))
normalSpokes = spokes.filter(s => !includeIds.has(s.id))

// Cluster + sort normal spokes
quadrants = directionClusterer(hub, normalSpokes) // Map<quadrant, SpokeEntry[]>

for each quadrant cluster:
budget = 28800s
dayPlaces = []

     // Fill from T2 nearest-neighbor, then T3 nearest-neighbor
     sortedCluster = [T2 sorted by NN, then T3 sorted by NN]

     for spoke in sortedCluster:
       if budget - spoke.travel_time_seconds >= 0:
         dayPlaces.push(spoke); budget -= spoke.travel_time_seconds
       else:
         unscheduled.push({...spoke, reason: "no_capacity"})

     // Force-include for this hub appended to this quadrant's day
     for spoke in forceSpokes:
       dayPlaces.push(spoke)  // ignore budget for forced

     push day { day: dayIndex, is_transit: false, hub, places: dayPlaces }
     dayIndex++
     if dayIndex > days:
       // remaining spokes from future quadrants/hubs → unscheduled
       break outer

Returns: { days: DayEntry[], unscheduled: UnscheduledEntry[] }

---

Step 7 — index.ts (handler)

Pattern matches region_children/index.ts exactly.

Deno.serve(async (req) => {
if (req.method === "OPTIONS") return new Response(null, { status: 204 });
if (req.method !== "POST") return errorResponse("Method not allowed", 405);

try {
// 1. Parse + validate
const body = await req.json().catch(() => ({}));
// validate root_place_id, start_place_id, days (1–30)

     // 2. scope_walker → T1 hubs
     // 3. Batch fetch spokes for all hub IDs (one query)
     // 4. Batch fetch spoke place details (one query on spoke_place_ids)
     // 5. hub_sequencer → ordered hubs + interHubMinutes
     // 6. day_allocator → { days, unscheduled }
     // 7. return jsonResponse(result)

} catch (err) {
// categorized error handling matching existing functions
}
});

Batch data fetching strategy (minimize DB round-trips):
Query 1: root place (maybeSingle)
Query 2: scope_walker hub resolution (1–3 queries depending on node_kind)
Query 3: hub_spokes for all hub IDs → .in("hub_place_id", hubIds)
Query 4: places for all spoke IDs → .in("id", spokeIds)
Query 5: hub_connections for hub pairs → .in("origin_hub_id", hubIds).in("destination_hub_id", hubIds)
Total: 5–7 queries, no N+1 patterns.

---

Step 8 — config.toml

Add after existing function registrations:
[functions.trip_generate]
enabled = true
verify_jwt = false
entrypoint = "./functions/trip_generate/index.ts"

---

Key Invariants to Preserve

- hub_spokes.travel_time_seconds (seconds) vs hub_connections.travel_time_minutes (minutes) — never mix
- Tier read from hub_spokes.tier, never places.tier
- CORS: OPTIONS → 204 (matching existing pattern; spec says 200 but codebase uses 204)
- No Discovery calls from this function — scope_walker only reads, never triggers region_discover

---

Verification

# 1. Serve the function

supabase functions serve trip_generate --no-verify-jwt --env-file .env.local

# 2. Single-city test (requires Manali or similar hub with populated spokes)

curl -X POST http://127.0.0.1:54321/functions/v1/trip_generate \
 -H "Content-Type: application/json" \
 -d '{"root_place_id":"<city_uuid>","start_place_id":"<city_uuid>","days":3}'

# Expected: { days: [...], unscheduled: [...] } — 3 day entries, compass-ordered places

# 3. Exclude test

curl ... -d '{"root_place_id":"...","start_place_id":"...","days":3,"exclude_place_ids":["<spoke_uuid>"]}'

# That spoke must not appear in days or unscheduled

# 4. Transit day test (requires two hubs with hub_connections travel_time_minutes > 240)

curl ... -d '{"root_place_id":"<country_uuid>","start_place_id":"<hub_a_uuid>","days":5}'

# Expect a day entry with is_transit: true and places: []

# 5. OPTIONS pre-flight

curl -X OPTIONS http://127.0.0.1:54321/functions/v1/trip_generate

# Expect 204

# 6. Bad input

curl -X POST ... -d '{}'

# Expect 400 { "error": "..." }

╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
