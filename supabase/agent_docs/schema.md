# Database Schema

## `places`

Core entity table.

| Column | Type | Notes |
|---|---|---|
| `id` | uuid | PK |
| `google_place_id` | text | unique, nullable |
| `name` | text | |
| `description` | text | nullable |
| `node_kind` | text | `country` \| `state` \| `city` \| `place` |
| `tier` | int | nullable; 1=T1 city, 2=hotspot, 3=gem |
| `parent_place_id` | uuid | FK → places; must be set explicitly — `enrichPlaceDetails` does not do DB lookups |
| `is_anchor` | bool | true for T1 hub cities |
| `anchor_source` | text | `derived` \| `manual` |
| `latitude`, `longitude` | float | |
| `location` | geography(Point,4326) | set by `enrichPlaceDetails`; required for PostGIS distance queries |
| `city`, `state`, `country` | text | |
| `rating`, `popularity_score` | float | |
| `user_ratings_total` | int | |
| `place_class`, `primary_type` | text | |
| `best_months` | int[] | default `{}` — months (1–12) when place gives best experience; set by LLM |
| `closed_months` | int[] | default `{}` — months when place is physically inaccessible; set by LLM |
| `is_manually_closed` | bool | default `false` — admin override via Studio; always hard-excludes from trip generation |

## `hub_spokes`

Traveler Orbit edges: T1 hub → T2/T3 spoke.

| Column | Type | Notes |
|---|---|---|
| `hub_place_id` | uuid | FK → places (city) |
| `spoke_place_id` | uuid | FK → places (place) |
| `tier` | int | 2 or 3 — canonical tier for this relationship |
| `travel_time_seconds` | int | **seconds** — never mix with hub_connections minutes |
| `distance_km` | float | |
| `transport_mode` | text | `driving` \| `transit` |

Unique on `(hub_place_id, spoke_place_id, transport_mode)`.

## `hub_connections`

T1 → T1 inter-city travel times.

| Column | Type | Notes |
|---|---|---|
| `origin_hub_id` | uuid | |
| `destination_hub_id` | uuid | |
| `travel_time_minutes` | int | **minutes** — never mix with hub_spokes seconds |
| `distance_km` | float | |
| `transport_type` | text | |

Unique on `(origin_hub_id, destination_hub_id, transport_type)`.

## `hub_population_status`

Cache for `region_populate` runs per T1 hub. Terminal statuses (`populated`, `partial`) valid 90 days. `force_refresh` enforces 6hr cooldown.

## `hub_discovery_status`

Cache for `region_discover` / `discoverHubs` runs per country/state node. Same TTL + cooldown pattern.

## Other tables (schema exists, not wired)

`trips`, `trip_stops`, `trip_segments`, `route_options`, `route_nodes`, `trip_progress`, `place_connections`, `place_visit_profiles`

---

## Migrations

| File | What it adds |
|---|---|
| `20260310174115_initial_schema.sql` | Base schema |
| `20260310192842_add_places_geospatial_index.sql` | PostGIS point + GIST index |
| `20260310213435_fix_places_schema.sql` | tier nullable, google_place_id unique |
| `20260417143000_support_place_hierarchy_nodes.sql` | node_kind, hierarchy uniqueness |
| `20260504162000_add_place_classification_fields.sql` | place_class, primary_type |
| `20260504174500_add_place_anchor_fields.sql` | is_anchor, anchor_source |
| `20260505103000_add_place_anchor_controls.sql` | anchor controls |
| `20260508100000_add_hub_spokes_and_population_status.sql` | hub_spokes + hub_population_status |
| `20260509100000_add_hub_population_expires_at.sql` | expires_at on hub_population_status |
| `20260510100000_add_hub_discovery_status.sql` | hub_discovery_status, hub_connections unique, `get_hub_pairs_within_distance` RPC |
| `20260510110000_add_nearest_hub_function.sql` | `nearest_hub_to_place` PostGIS RPC |
| `20260511100000_add_nearest_hub_to_coords_function.sql` | `nearest_hub_to_coords` PostGIS RPC |
| `20260511120000_add_best_months_to_places.sql` | `best_months int[]` on places |
| `20260511130000_add_closed_months_and_manual_close.sql` | `closed_months int[]` + `is_manually_closed bool` on places |
