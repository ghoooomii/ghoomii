# Edge Function Reference

## `search_places`

- `POST /functions/v1/search_places`
- Body: `{place_id?, query?}`
- Response: array of `places` rows

1. Look up by `google_place_id` in DB cache
2. If miss → Google Place Details → normalize → upsert
3. If no `place_id` → two-pass DB lookup: hierarchy nodes (country/state/city) by name first, then POIs by name/city/locality. **Never match POIs on `state`/`country` columns** — returns wrong results (e.g. all Indian places when searching "India")
4. After upsert: `linkSpokeToNearestHub()` fire-and-forget — finds nearest T1 city within 80km, estimates `travel_time_seconds = (distanceKm / 40) * 3600`, upserts into `hub_spokes` if `node_kind=place` and `tier` in (2,3)

---

## `region_populate`

- `POST /functions/v1/region_populate`
- Body: `{hub_place_id, force_refresh?, search_radius_km?, max_travel_time_s?, transport_mode?}`
- Defaults: `search_radius_km=150`, `max_travel_time_s=14400` (4hr), `transport_mode=driving`
- Response: `{status, hub, spokes: [{id, name, tier, travel_time_seconds, distance_km}]}`

Pipeline:
1. Check `hub_population_status` cache (90d TTL; `force_refresh` enforces 6hr cooldown)
2. Set status → `pending`
3. LLM (`classifySpokes`) → `{name, tier, reason, best_months, closed_months}` per place
4. Google Text Search → resolve each name to `place_id + coords`, filter excluded types
5. Proximity dedup at 500m radius
6. Google Distance Matrix (batched 25, transit fallback for `NOT_FOUND`)
7. Filter by `max_travel_time_s`
8. Google Place Details → `enrichPlaceDetails` → upsert into `places` (with `best_months`, `closed_months`)
9. `isSpokeEligible`: exclude admin areas, routes, `node_kind≠place`
10. Upsert into `hub_spokes`
11. Update `hub_population_status` → `populated` or `partial`, `expires_at = NOW() + 90d`

---

## `region_discover`

- `POST /functions/v1/region_discover`
- Body: `{parent_place_id, force_refresh?}` — `parent_place_id` must be `country` or `state`
- Response: `{status, parentName, hub_count, hubs: [{id, name, latitude, longitude}]}`

Thin wrapper over `_shared/discover_hubs.ts`. Checks `hub_discovery_status` cache (90d TTL, 6hr cooldown on force_refresh), calls `classifyHubs` LLM, resolves via Google Text Search + Place Details, upserts with `parent_place_id` set explicitly.

---

## `region_children`

- `POST /functions/v1/region_children`
- Body: `{parent_place_id, node_kind: "state" | "city"}`
- Queries `places WHERE parent_place_id=? AND node_kind=?`
- If empty + `node_kind="city"`: triggers `discoverHubs()` inline then re-queries
- If empty + `node_kind="state"`: returns `{status: "needs_discovery", children: []}`

---

## `trip_generate`

- `POST /functions/v1/trip_generate`
- Body: `{ root_place_id, start_place_id, days (1–30), travel_month? (1–12), include_place_ids?, exclude_place_ids?, skip_llm_reorder? }`
- Response: `{ days: [{day, is_transit, hub, places: [{id, name, tier, travel_time_seconds, distance_km, is_off_season?}]}], unscheduled: [{id, name, reason}] }`
- `unscheduled.reason` values: `"no_capacity" | "excluded" | "unreachable" | "closed"`

Pipeline (5 batch DB queries, no N+1):
1. `scope_walker.ts` → T1 hub list from `root_place_id`
2. Batch fetch `hub_spokes` + place coords/seasonal fields
3. `hub_sequencer.ts` → greedy NN over `hub_connections.travel_time_minutes` from `start_place_id`
4. `day_allocator.ts` → seasonal filter, then compass clustering + day budget

**Seasonal filter** (applied before budget):
- `is_manually_closed=true` → `unscheduled[reason:"closed"]` — ignores `include_place_ids`
- `closed_months` contains `travel_month` → `unscheduled[reason:"closed"]` — ignores `include_place_ids`
- `best_months` set but doesn't contain `travel_month` → scheduled with `is_off_season: true`
- No `travel_month` → no seasonal filtering (only `is_manually_closed` still gates)

**Day budget**: 8hr (28800s); N/E/S/W compass quadrant clustering via `bearingDeg`; transit day when inter-hub > 240 min; `include_place_ids` bypass budget; `exclude_place_ids` omit entirely.

---

## `hub_connections_populate`

- `POST /functions/v1/hub_connections_populate`
- Body: `{country?, force_refresh?}`
- Response: `{pairs_processed, pairs_inserted, pairs_skipped}`

Calls PostGIS RPC `get_hub_pairs_within_distance(2000km, country?)`, skips existing rows unless `force_refresh`, batches Distance Matrix (25 per origin), stores both A→B and B→A with `travel_time_minutes = Math.round(seconds / 60)`. Conflict key: `(origin_hub_id, destination_hub_id, transport_type)`.

---

## Shared Helpers

| File | Purpose |
|---|---|
| `_shared/llm.ts` | `classifySpokes` → `LLMSpoke[]` (best_months, closed_months); `classifyHubs` → `LLMHub[]`; OpenAI → Groq fallback |
| `_shared/place_enrichment.ts` | Normalizes Google Place Details into `places` schema — node_kind, tier, popularity_score, hierarchy |
| `_shared/discover_hubs.ts` | Core T1 discovery logic shared by `region_discover` + `region_children` |
| `_shared/google_helper.ts` | Extracts city/state/country from Google address components |
| `_shared/geo.ts` | `haversineDistance()` + `bearingDeg()` |
| `_shared/env.ts` | API key readers — reads `Deno.env.get()` first, falls back to `.env.local` parse |
| `_shared/supabase_client.ts` | Supabase Edge Function client |
| `_shared/http.ts` | `jsonResponse` + `errorResponse` helpers |
