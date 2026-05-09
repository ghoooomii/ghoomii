# 01 — `trip_generate` Edge Function

## What This Feature Does

Implements the core trip planning algorithm as a Supabase Edge Function. Given a root geographic scope (country, state, or city) and a number of days, it walks the knowledge graph, sequences hub cities using nearest-neighbor routing, clusters daily spokes by compass direction, allocates places to days within an 8-hour budget, and returns a structured itinerary.

This is a **backend-only** feature. The Flutter screens that call this function are covered in `03_trip_planning_flutter.md`.

**Prerequisite:** `02_knowledge_graph_population.md` must be complete — `trip_generate` reads from `region_discover`, `region_children`, and `hub_connections`.

---

## Entry Points (what the user can select to start a trip)

| Selection | Example           | Behaviour                                               |
| --------- | ----------------- | ------------------------------------------------------- |
| Country   | Australia         | Discover states → T1 cities per state → spokes per city |
| State     | Western Australia | Discover T1 cities → spokes per city                    |
| City      | Sydney            | Spokes directly via `region_populate`                   |

All three entry points flow through `search_places` and land as a `places` row with the correct `node_kind`.

---

## Edge Function: `trip_generate`

**Endpoint:** `POST /functions/v1/trip_generate`

**Request:**

```typescript
interface TripGenerateRequest {
  root_place_id: string;       // country / state / city uuid
  start_place_id: string;      // starting hub city uuid
  days: number;                // 1–30
  include_place_ids?: string[]; // force-include these place uuids
  exclude_place_ids?: string[]; // force-exclude these place uuids
}
```

**Response:**

```typescript
interface TripGenerateResponse {
  days: Array<{
    day: number;
    hub: { id: string; name: string };
    places: Array<{
      id: string;
      name: string;
      tier: number;
      travel_time_seconds: number;
      distance_km: number;
    }>;
  }>;
  unscheduled: Array<{
    id: string;
    name: string;
    reason: "no_capacity" | "excluded" | "unreachable";
  }>;
}
```

---

## Pipeline

1. Walk scope tree: `root_place_id` → states (if country) → T1 cities → T2/T3 spokes from `hub_spokes`
2. For any T1 city with no spokes: call `region_populate` inline before proceeding
3. Score and select spokes: prioritize T2 first, fill remaining budget with T3
4. Sequence hub cities: greedy nearest-neighbor from `start_place_id` using `hub_connections.travel_time_minutes`
5. Allocate days per hub: cumulative `travel_time_seconds`, 8hr (28800s) day budget
6. Inject transit days: inter-hub travel > 4hr → insert a transit day with no spokes
7. Order places within each day: compass-quadrant clustering + nearest-neighbor within cluster
8. Apply user overrides: force-include or force-exclude specific place uuids

---

## Routing Algorithm Detail

### Macro: Hub City Sequencing

**Greedy Nearest Neighbor from `start_place_id`**

```
Start: Sydney
Hubs: Sydney, Gold Coast, Cairns

Step 1: Sydney → nearest unvisited → Gold Coast (uses hub_connections travel time)
Step 2: Gold Coast → nearest unvisited → Cairns
```

Uses `hub_connections.travel_time_minutes`. Do not estimate via haversine.

Transit day threshold: inter-hub travel > 4hr (240 min) → insert transit day.

### Micro: Place Ordering Within a Day

1. Compute bearing from hub to each spoke
2. Group into compass quadrants (N / E / S / W)
3. One quadrant cluster per day — no cross-quadrant zigzag
4. Within cluster: nearest-neighbor from hub → next → next

```
Day 1 Manali (N cluster): Solang Valley → Rohtang Pass → back
Day 2 Manali (S cluster): Naggar → back
```

### Day Budget

- Default: 28800s (8hr)
- Spokes added until budget exhausted → overflow to next day → excess → `unscheduled`

### Multi-Hub Day Edge Case

Combine two hubs on the same day only when both are within 30 min of each other.

---

## Internal Components

| Component               | Input                                      | Output                 |
| ----------------------- | ------------------------------------------ | ---------------------- |
| Hub sequencer           | hub list + start point + `hub_connections` | ordered hub list       |
| Day allocator           | ordered hubs + spoke travel times          | hub → day assignments  |
| Direction clusterer     | hub coords + spoke coords                  | spoke → quadrant map   |
| Nearest-neighbor sorter | hub + spoke list for a day                 | ordered place list     |
| Transit day injector    | inter-hub travel time                      | extra day row inserted |

Implement each as a pure function in `supabase/functions/trip_generate/`. Do not inline logic in the handler.

---

## Database Changes

No new tables. Reads from:

- `places` — node_kind, coordinates, name
- `hub_spokes` — T2/T3 spokes per hub, travel_time_seconds, tier
- `hub_connections` — inter-hub travel_time_minutes
- `hub_population_status` — to decide whether to call region_populate inline

---

## Files to Create

- `supabase/functions/trip_generate/index.ts` — Edge Function handler + CORS
- `supabase/functions/trip_generate/hub_sequencer.ts` — greedy nearest-neighbor
- `supabase/functions/trip_generate/day_allocator.ts` — day budget + transit injection
- `supabase/functions/trip_generate/direction_clusterer.ts` — compass quadrant grouping
- `supabase/functions/trip_generate/nearest_neighbor.ts` — within-day place ordering

## Files to Change

- `supabase/config.toml` — register `trip_generate` function (`verify_jwt = false`)

---

## Rules for Implementation

- TypeScript only — no JavaScript
- Use the Supabase client from `_shared/supabase_client.ts`; never instantiate a new one
- Parameterised queries only — no string-interpolated SQL
- Each routing component must be a pure function in its own file — not inlined in the handler
- Read `hub_connections.travel_time_minutes` (minutes) — never mix with `hub_spokes.travel_time_seconds` (seconds)
- Do not call Distance Matrix from this function — travel times must already exist in DB
- Edge Function must handle CORS (`OPTIONS` pre-flight) and return JSON errors with appropriate HTTP status codes
- Follow existing `_shared/` helper patterns

---

## Definition of Done

- [ ] `POST /functions/v1/trip_generate` with `root_place_id=<city_uuid>`, `days=3` returns a valid itinerary JSON
- [ ] Response groups places by day with correct hub assigned per day
- [ ] `unscheduled` array is present (may be empty)
- [ ] Places within a day are in compass-clustered nearest-neighbor order (verify manually against a known hub)
- [ ] Inter-hub travel > 4hr injects a transit day with empty `places` array
- [ ] `force_include` and `force_exclude` overrides are respected
- [ ] Invalid `root_place_id` returns `400` with JSON error
- [ ] Function registered in `supabase/config.toml` and loads with `supabase functions serve`
