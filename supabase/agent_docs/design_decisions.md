# Design Decisions & Gotchas

## Units — never mix these

- `hub_connections.travel_time_minutes` — integer **minutes**
- `hub_spokes.travel_time_seconds` — integer **seconds**

## Tier lives on the relationship, not the entity

`hub_spokes.tier` is canonical. A mountain pass can be T2 from Manali and T3 from Kullu. `places.tier` is only used for T1 cities (value=1).

## Mountain road problem

Straight-line distance ≠ travel time (30km can be 3hr in Himachal Pradesh). Distance Matrix API is the truth — LLM only suggests place names, Google resolves real travel times.

## Seasonal place data

- `closed_months` — LLM-populated months when the place is physically inaccessible (road closed, site shut). Hard-excludes from `trip_generate` regardless of `include_place_ids`.
- `best_months` — LLM-populated months for best experience; still visitable outside these. `trip_generate` includes the place with `is_off_season: true`.
- `is_manually_closed` — admin override via Studio. Always hard-excludes, no `travel_month` needed.

## parent_place_id must be set explicitly

`enrichPlaceDetails()` does not do DB lookups. When upserting discovered hubs in `discoverHubs()`, always pass and set `parent_place_id` explicitly — without it, cities land with `parent_place_id = null`.

## EXCLUDED_HUB_PRIMARY_TYPES intentionally omits "political" and "locality"

Google returns city results with those types. Excluding them silently drops all cities.

## Two-pass DB lookup in search_places

Hierarchy nodes (country/state/city) matched by name only. POIs matched by name/city/locality. **Never match POIs on `state`/`country`** — returns every place in the region (e.g. all of India when searching "India").

## Transit fallback in Distance Matrix

Google returns `NOT_FOUND` for driving on islands/ferry routes. `batchDistanceMatrix()` retries those destinations with `transit` mode.

## Auto-linking on search_places

`linkSpokeToNearestHub()` runs fire-and-forget after every `search_places` upsert. Uses haversine at 40 km/h effective speed — approximate but sufficient for discovery.

## location column required for PostGIS

`get_hub_pairs_within_distance` and nearest-hub RPCs require `places.location` (geography Point) to be populated. Always use `enrichPlaceDetails` which sets this column.

## api_config.dart placeDetails getter — no matching Edge Function

`api_config.dart` declares a `placeDetails` getter. There is no `/functions/v1/place_details` endpoint — calling it returns 404.
