# Spec: Trip Generation Edge Function

## Overview

`trip_generate` is the core Supabase Edge Function that converts a geographic scope (country, state, or city) and a day count into a structured itinerary. It walks the knowledge graph already seeded by `region_discover`, `region_populate`, and `hub_connections_populate`, sequences hub cities using greedy nearest-neighbor routing, clusters daily spokes by compass quadrant, allocates places within an 8-hour day budget, injects transit days for long inter-hub legs, and respects user include/exclude overrides. This is a pure backend feature — the Flutter screens that drive it are specced separately in `03_trip_planning_flutter.md`.

## Depends on

- `region_discover` + `region_children` (spec `01`) — T1 hub cities must exist in `places` with `node_kind=city`, `is_anchor=true`
- `region_populate` (built) — `hub_spokes` rows with `travel_time_seconds` and `tier` must exist per hub
- `hub_connections_populate` (spec `01`) — `hub_connections` rows with `travel_time_minutes` must exist for T1 pairs
- `_shared/supabase_client.ts` — Supabase client
- `_shared/http.ts` — `jsonResponse`, `errorResponse`
- `_shared/geo.ts` — `haversineDistance`; will add `bearingDeg()` helper here

## Edge Function Endpoints

### `POST /functions/v1/trip_generate`

Called by the mobile app (Flutter `TripService`) to generate a full itinerary.

**Request:**

```typescript
interface TripGenerateRequest {
  root_place_id: string; // UUID of country / state / city in places table
  start_place_id: string; // UUID of the starting T1 hub city
  days: number; // 1–30
  include_place_ids?: string[]; // force-include these spoke UUIDs
  exclude_place_ids?: string[]; // force-exclude these spoke UUIDs
}
```

**Response:**

```typescript
interface TripGenerateResponse {
  days: Array<{
    day: number;
    is_transit: boolean; // true = long travel day, no places
    hub: {
      id: string;
      name: string;
      latitude: number | null;
      longitude: number | null;
    };
    places: Array<{
      id: string;
      name: string;
      tier: number; // 2 or 3 (from hub_spokes.tier)
      travel_time_seconds: number;
      distance_km: number | null;
    }>;
  }>;
  unscheduled: Array<{
    id: string;
    name: string;
    reason: "no_capacity" | "excluded" | "unreachable";
  }>;
}
```

**Errors:**

- `400` — missing/invalid `root_place_id`, `start_place_id`, or `days` out of range
- `404` — `root_place_id` not found in `places`
- `500` — unexpected DB error

## Database Changes

No new tables or migrations. Reads from existing tables only:

| Table                   | Columns read                                                                       |
| ----------------------- | ---------------------------------------------------------------------------------- |
| `places`                | `id`, `name`, `node_kind`, `parent_place_id`, `latitude`, `longitude`, `is_anchor` |
| `hub_spokes`            | `hub_place_id`, `spoke_place_id`, `tier`, `travel_time_seconds`, `distance_km`     |
| `hub_connections`       | `origin_hub_id`, `destination_hub_id`, `travel_time_minutes`                       |
| `hub_population_status` | `hub_place_id`, `status` (to detect unpopulated hubs)                              |

**Critical unit invariant:** `hub_spokes.travel_time_seconds` is seconds. `hub_connections.travel_time_minutes` is minutes. Never mix them in the same comparison.

## Flutter Screens & Widgets

**No Flutter changes in this spec.** Flutter integration is in spec `03_trip_planning_flutter.md`.

## Files to Change

- `supabase/config.toml` — register `trip_generate` (`verify_jwt = false`)
- `supabase/functions/_shared/geo.ts` — add `bearingDeg(lat1, lon1, lat2, lon2): number` helper (returns 0–360°, clockwise from north)

## Files to Create

- `supabase/functions/trip_generate/index.ts` — Edge Function handler: parse + validate request, CORS, orchestrate pipeline, return response
- `supabase/functions/trip_generate/scope_walker.ts` — walk `root_place_id` down to T1 hubs: country → states → cities, or state → cities, or city directly
- `supabase/functions/trip_generate/hub_sequencer.ts` — greedy nearest-neighbor from `start_place_id` over `hub_connections.travel_time_minutes`
- `supabase/functions/trip_generate/day_allocator.ts` — assign hubs to days (8hr budget = 28800s), inject transit days for inter-hub legs > 240 min
- `supabase/functions/trip_generate/direction_clusterer.ts` — group spokes into N/E/S/W compass quadrants using `bearingDeg()` from `_shared/geo.ts`
- `supabase/functions/trip_generate/nearest_neighbor.ts` — order spokes within a quadrant cluster: nearest-neighbor from hub → next → next

## New Dependencies

- Flutter packages: **None** (this spec is backend-only)
- Deno/npm imports: **None** — all helpers available in `_shared/`

## Rules for Implementation

- TypeScript only — no JavaScript
- Use the Supabase client from `_shared/supabase_client.ts`; never instantiate a new one
- Parameterised queries only — no string-interpolated SQL
- No new migrations — all tables already exist; do not run `supabase gen types` for this spec
- Each routing component is a pure function in its own file — no logic inlined in `index.ts` beyond orchestration
- `hub_spokes.travel_time_seconds` is seconds; `hub_connections.travel_time_minutes` is minutes — never mix units in comparisons or budget math
- Transit day threshold: inter-hub `travel_time_minutes > 240` (4hr) → insert transit day with `is_transit: true` and empty `places: []`
- Day budget: 28800s (8hr) cumulative `travel_time_seconds` per non-transit day
- Tier on relationship: read tier from `hub_spokes.tier`, never from `places.tier`
- Hub sequencing must use `hub_connections` travel times — do not fall back to `haversineDistance` from `_shared/geo.ts` for ordering
- `scope_walker.ts`: if `root_place_id` is a city (`node_kind=city`), use it directly as the single hub; do not call region_discover inline — that is `region_children`'s responsibility
- If a T1 hub has no `hub_spokes` rows and no `hub_population_status` row with `status=populated`, include the hub in the sequence but return its spokes as empty (do not trigger `region_populate` — that is a seeding concern, not a read concern)
- Force-include overrides: if a `place_id` is in `include_place_ids`, add it to the day even if budget is exhausted; mark tier and travel time from its `hub_spokes` row
- Force-exclude overrides: if a `place_id` is in `exclude_place_ids`, skip it unconditionally and do not add to `unscheduled`
- `_shared/geo.ts` addition: `bearingDeg` must be a pure function with no side effects; add it at the bottom of the existing file, do not restructure it
- Edge Function must respond to `OPTIONS` pre-flight with `200` and CORS headers before any other processing
- Use `errorResponse()` from `_shared/http.ts` for all error returns
- Do not conflate `region_populate` (DB seeding) with this function (DB reading)
- `search_places` and `region_populate` are the two live backend flows — this function must not import from or modify their files

## Definition of Done

- [ ] `POST /functions/v1/trip_generate` with `root_place_id=<city_uuid>`, `start_place_id=<same_uuid>`, `days=3` returns valid JSON matching the response interface
- [ ] Response contains exactly 3 days (or fewer if day budget exhausts available spokes before day 3)
- [ ] Each day's `places` are ordered in compass-clustered nearest-neighbor sequence (verify manually: places in one directional cluster, not zigzagging)
- [ ] `is_transit: false` on regular days; `is_transit: true` on injected transit days with empty `places` array
- [ ] Inter-hub travel > 4hr (240 min in `hub_connections`) injects a transit day — verify with two hubs that have `travel_time_minutes > 240`
- [ ] `unscheduled` array is present (may be empty); overflow places appear here with `reason: "no_capacity"`
- [ ] `exclude_place_ids` excludes a place — it does not appear in any day or in `unscheduled`
- [ ] `include_place_ids` forces a place onto a day even when budget is at limit
- [ ] Country-scoped request (`node_kind=country`) returns hubs from multiple states
- [ ] `400` returned for missing `root_place_id`; `404` returned for unknown UUID
- [ ] `OPTIONS` pre-flight returns `200` with CORS headers
- [ ] Function registered in `supabase/config.toml` and loads cleanly with `supabase functions serve trip_generate --no-verify-jwt --env-file .env.local`
