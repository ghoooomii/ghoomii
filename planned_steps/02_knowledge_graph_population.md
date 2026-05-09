# 02 — Knowledge Graph Population

## What This Feature Does

Extends the knowledge graph from T2/T3 spoke discovery (already done) up to T1 city discovery and inter-hub routing. Enables the app to answer:
- "What are the T1 hub cities in Western Australia?" (`region_discover`)
- "What states/cities are under Australia in the DB?" (`region_children`)
- "How long does it take to travel from Sydney to Cairns?" (`hub_connections`)

This is a **prerequisite for `trip_generate`** (`01_trip_planning_itinerary.md`).

---

## What Is Already Done

- `region_populate` — T2/T3 spoke discovery for a T1 city (LLM + Google + Distance Matrix)
- `hub_spokes` — travel times from T1 hub to T2/T3 spokes
- `hub_population_status` — cache/TTL tracking per hub
- `search_places` — stores country/state/city nodes when user searches them

---

## What Needs to Be Built

### 1. `region_discover` (new Edge Function)

**Purpose:** Given a country or state node, discover and seed its T1 hub cities.

Same pipeline as `region_populate` but one level up:

```
region_populate:  LLM suggests T2/T3 place names  → Google resolves → hub_spokes
region_discover:  LLM suggests T1 city names       → Google resolves → places (node_kind=city)
```

LLM over Google admin hierarchy because Google returns every suburb and town. LLM filters to traveler-relevant destination cities only.

Input:
```json
{ "parent_place_id": "<uuid>", "force_refresh": false }
```

Output:
```json
{
  "status": "populated",
  "parent": "Western Australia",
  "hubs": [{ "id", "name", "latitude", "longitude" }]
}
```

Pipeline:
1. Check `hub_discovery_status` cache (90-day TTL, 6hr cooldown on `force_refresh`)
2. Set status → `pending`
3. LLM (`classifyHubs`) → list of `{ name, reason }` city names
4. Google Text Search → resolve each to `place_id + coords`
5. Filter excluded types (same `EXCLUDED_SPOKE_PRIMARY_TYPES` logic)
6. Google Place Details → `enrichPlaceDetails()` → upsert as `node_kind=city, tier=1, is_anchor=true`
7. Update `hub_discovery_status` → `populated`, set `expires_at = NOW() + 90 days`

LLM system prompt:
- Identify major traveler destination cities (T1 hubs) in the given state/country
- Exclude: small towns, purely administrative capitals with no tourism, transit-only hubs
- Include: cities travelers base themselves in for multi-day stays
- Aim for 5–15 cities depending on region size
- Return `{"cities": [{"name": "string", "reason": "string"}]}`

### 2. `region_children` (new Edge Function)

**Purpose:** Fetch cached child nodes under a parent. Used by Flutter drill-down UI and `trip_generate`.

Input:
```json
{ "parent_place_id": "<uuid>", "node_kind": "city" }
```

Behaviour:
- Query `places WHERE parent_place_id = <uuid> AND node_kind = <requested>`
- If empty and `node_kind = "city"`: trigger `region_discover` inline, return results
- If empty and `node_kind = "state"`: return `{ status: "needs_discovery" }` (states come from Google admin hierarchy, not LLM — separate concern)

Output:
```json
{
  "status": "populated",
  "children": [{ "id", "name", "node_kind", "latitude", "longitude" }]
}
```

### 3. Populate `hub_connections` (new migration + script)

**Purpose:** Store inter-hub (T1↔T1) travel times. Required for macro routing in `trip_generate`.

`hub_connections` table already exists in schema but is empty.

Population strategy:
- For each pair of T1 cities in the same country: call Google Distance Matrix
- Store `travel_time_minutes`, `distance_km`, `transport_type`
- Pre-filter pairs using PostGIS `ST_Distance` — only call Distance Matrix for pairs < 2000km apart. Do not use the JS `haversineDistance` fn for this.

This can be a one-off admin script or a new Edge Function `hub_connections_populate` triggered after `region_discover` seeds new T1 cities.

### 4. New DB table: `hub_discovery_status`

Same pattern as `hub_population_status`.

```sql
create table hub_discovery_status (
  id              uuid primary key default gen_random_uuid(),
  parent_place_id uuid not null references places(id),
  status          text not null check (status in ('pending','populated','partial','failed')),
  hub_count       int,
  error_message   text,
  populated_at    timestamptz,
  updated_at      timestamptz default now(),
  expires_at      timestamptz
);

create index idx_hub_discovery_expires
  on hub_discovery_status(parent_place_id, expires_at)
  where status in ('populated', 'partial');
```

---

## Data Flow

```
User selects "Western Australia"
  → region_children(WA_id, "city")
      → DB empty → triggers region_discover(WA_id)
          → LLM: [Perth, Broome, Margaret River, Albany, Esperance]
          → Google resolves each → upsert as T1 cities
      → returns T1 city list

  → for each T1 city: region_populate(city_id)
      → T2/T3 spokes seeded (already built)

  → hub_connections populated for WA T1 pairs
      → Perth↔Broome: 14hr drive
      → Perth↔Margaret River: 3hr drive
      → ...
```

---

## Build Order

1. Migration: `hub_discovery_status` table
2. `region_discover` Edge Function + LLM `classifyHubs` prompt
3. `region_children` Edge Function
4. `hub_connections` population script or Edge Function
5. Register all new functions in `supabase/config.toml`
6. Test: `region_discover("Western Australia")` → verify T1 cities in DB
7. Test: `region_children(WA_id, "city")` → returns populated list
8. Test: `hub_connections` rows exist for WA T1 pairs

---

## Config Changes Needed

Add to `supabase/config.toml`:
```toml
[functions.region_discover]
enabled = true
verify_jwt = false
entrypoint = "./functions/region_discover/index.ts"

[functions.region_children]
enabled = true
verify_jwt = false
entrypoint = "./functions/region_children/index.ts"
```
