# Spec: Knowledge Graph APIs

## Overview

This feature extends the knowledge graph upward from T2/T3 spoke discovery (already built via `region_populate`) to T1 hub city discovery and inter-hub routing. It adds three new capabilities: `region_discover` seeds T1 hub cities for a state or country using LLM + Google; `region_children` returns cached child nodes for drill-down navigation; and a `hub_connections_populate` script fills inter-hub travel times into the existing `hub_connections` table. Together these three pieces form the prerequisite data layer for `trip_generate` (spec `02`).

## Depends on

- `region_populate` (built) — same pipeline pattern, shared helpers
- `search_places` (built) — `enrichPlaceDetails`, `_shared/place_enrichment.ts`
- `_shared/llm.ts` (built) — extend with `classifyHubs` alongside existing `classifySpokes`
- `_shared/env.ts` (built) — LLM key readers already present
- `hub_connections` table (exists in schema, empty) — needs population
- `hub_population_status` migration pattern — `hub_discovery_status` mirrors it

## Edge Function Endpoints

### `POST /functions/v1/region_discover`

Discovers T1 hub cities for a given country or state node. Called by admin tooling and internally by `region_children` when the DB has no cities for a parent.

**Request:**
```typescript
interface RegionDiscoverRequest {
  parent_place_id: string;   // UUID of country or state node in places table
  force_refresh?: boolean;   // bypass 90-day cache (subject to 6hr cooldown)
}
```

**Response:**
```typescript
interface RegionDiscoverResponse {
  status: "populated" | "partial" | "failed" | "cached";
  parent: string;            // name of the parent place
  hub_count: number;
  hubs: Array<{
    id: string;
    name: string;
    latitude: number | null;
    longitude: number | null;
  }>;
}
```

---

### `POST /functions/v1/region_children`

Returns child nodes (states or cities) under a parent place from the DB. If no cities exist and `node_kind="city"`, triggers `region_discover` inline before responding.

**Request:**
```typescript
interface RegionChildrenRequest {
  parent_place_id: string;
  node_kind: "state" | "city";
}
```

**Response:**
```typescript
interface RegionChildrenResponse {
  status: "populated" | "needs_discovery" | "empty";
  children: Array<{
    id: string;
    name: string;
    node_kind: string;
    latitude: number | null;
    longitude: number | null;
  }>;
}
```

---

### `POST /functions/v1/hub_connections_populate`

Populates `hub_connections` with inter-hub travel times for T1 city pairs in the same country. Uses Google Distance Matrix. Called after `region_discover` seeds new hubs, or manually to refresh.

**Request:**
```typescript
interface HubConnectionsPopulateRequest {
  country?: string;          // limit to one country; omit to process all
  force_refresh?: boolean;
}
```

**Response:**
```typescript
interface HubConnectionsPopulateResponse {
  pairs_processed: number;
  pairs_inserted: number;
  pairs_skipped: number;     // >2000km threshold — assume flight, skip
}
```

## Database changes

### New table: `hub_discovery_status`

Tracks LLM discovery runs per country/state node. Same pattern as `hub_population_status`.

```sql
create table if not exists hub_discovery_status (
  id              uuid primary key default gen_random_uuid(),
  parent_place_id uuid not null references places(id) on delete cascade,
  status          text not null default 'pending'
                    check (status in ('pending', 'populated', 'partial', 'failed')),
  hub_count       integer not null default 0,
  error_message   text,
  populated_at    timestamptz,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now(),
  expires_at      timestamptz
);

create index if not exists idx_hub_discovery_expires
  on hub_discovery_status(parent_place_id, expires_at)
  where status in ('populated', 'partial');
```

### Note on `hub_connections`

`hub_connections` already exists with these columns (verified from `database.types.ts`):
- `origin_hub_id uuid`
- `destination_hub_id uuid`
- `travel_time_minutes numeric` — **minutes, not seconds**
- `distance_km numeric`
- `transport_type text`
- `scenic_score numeric`

No new columns needed. `hub_connections_populate` writes into this existing table.

After migration:
```
supabase db reset
supabase gen types typescript --local > types/database.types.ts
```

## Flutter Screens & Widgets

**No Flutter changes in this spec.** This is a pure backend/data layer feature. Flutter integration (drill-down UI using `region_children`) is part of spec `02` (trip planning).

## Files to change

- `supabase/functions/_shared/llm.ts` — add `classifyHubs()` alongside `classifySpokes()`
- `supabase/config.toml` — register three new Edge Functions

## Files to create

- `supabase/migrations/20260510100000_add_hub_discovery_status.sql` — new table
- `supabase/functions/region_discover/index.ts` — T1 city discovery Edge Function
- `supabase/functions/region_children/index.ts` — child node fetch Edge Function
- `supabase/functions/hub_connections_populate/index.ts` — inter-hub Distance Matrix Edge Function

## New dependencies

- Flutter packages: **None**
- Deno/Edge Function imports: **None** — all needed helpers already exist in `_shared/`

## Rules for implementation

- TypeScript only for Edge Functions — no JavaScript
- Use the Supabase client from `_shared/supabase_client.ts`; never instantiate a new one
- Parameterised queries only — no string-interpolated SQL
- Always run `supabase gen types` after any migration
- Tier lives on `hub_spokes.tier`, not `places.tier` — never write tier to the places entity for spokes
- Do not conflate `region_populate` (DB seeding) with trip planning (reading from DB)
- Follow existing `_shared/` helper patterns — extend `llm.ts` with `classifyHubs`, do not duplicate `callOpenAICompatible`
- `search_places` and `region_populate` must not be broken by any changes to `_shared/llm.ts`
- Edge Functions must handle CORS (`OPTIONS` pre-flight) and return JSON errors with appropriate HTTP status codes
- `hub_connections.travel_time_minutes` is **minutes** not seconds — do not write seconds into this column
- `region_discover` pipeline: cache check → pending → LLM → Text Search → Place Details → enrichPlaceDetails → upsert as `node_kind=city, tier=1, is_anchor=true` → update `hub_discovery_status`
- `region_children` with `node_kind="city"` and empty result: call `region_discover` inline and return its hubs, do not return empty
- `hub_connections_populate`: only process pairs within 2000km straight-line distance — use PostGIS `ST_Distance(a.location, b.location) / 1000 < 2000` for the pre-filter, not the JS `haversineDistance` fn from `_shared/geo.ts`
- `hub_connections_populate`: store both directions (A→B and B→A) as separate rows
- Use `ignoreDuplicates: true` on upsert for `hub_connections` — idempotent on re-run
- `classifyHubs` LLM prompt: return `{"cities": [{"name": "string", "reason": "string"}]}` — no tier field (all T1)

## Definition of done

- [ ] `supabase db reset` succeeds with the new `hub_discovery_status` migration applied
- [ ] `supabase gen types typescript --local` produces types that include `hub_discovery_status`
- [ ] `POST /region_discover` with a valid state `parent_place_id` (e.g. Himachal Pradesh) returns `status: "populated"` and at least 3 hubs including Manali
- [ ] After `region_discover`, the returned hub UUIDs exist in `places` with `node_kind=city`, `tier=1`, `is_anchor=true`
- [ ] `hub_discovery_status` row exists for the parent with `status="populated"` and `expires_at` ~90 days out
- [ ] Second call to `region_discover` (no `force_refresh`) returns `status: "cached"` without calling the LLM
- [ ] `POST /region_children` with `node_kind="city"` on a parent that has cached cities returns those cities
- [ ] `POST /region_children` with `node_kind="city"` on a parent with no cached cities triggers discovery and returns hubs in same response
- [ ] `POST /hub_connections_populate` with `country="India"` inserts rows into `hub_connections` for known T1 pairs (e.g. Manali↔Shimla, Manali↔Dharamshala)
- [ ] `hub_connections` rows have `travel_time_minutes` populated (not null), not seconds
- [ ] Pairs over 2000km straight-line are skipped (not inserted)
- [ ] All three Edge Functions return `{"error": "..."}` with a 4xx/5xx status on bad input
