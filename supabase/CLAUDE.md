# CLAUDE.md — Supabase

This file provides guidance to Claude Code (claude.ai/code) when working in the `supabase/` directory.

## Purpose

Active backend for Ghoomii. Supabase Postgres + Edge Functions.

Two live backend flows:

1. **`search_places`** — user-triggered place lookup and caching (Google Places → Postgres)
2. **`region_populate`** — admin/tooling agent that discovers T2/T3 spokes around a T1 hub city (LLM + Google → Postgres)

## Directory Layout

- `config.toml` — local Supabase project config, Edge Function registration
- `migrations/` — schema evolution in order
- `functions/` — Edge Functions + shared helpers
- `tests/` — Deno tests for shared helpers (not live HTTP behavior)
- `snippets/` — ad hoc SQL scratch files

## Local Runtime

Ports:

- `54321`: API / Edge Functions
- `54322`: Postgres
- `54323`: Studio
- `54324`: Inbucket

All three active Edge Functions run with `verify_jwt = false`.

Required env vars (in `.env.local` at repo root):

- `GOOGLE_PLACES_API_KEY`
- `OPENAI_API_KEY` (primary LLM)
- `GROQ_API_KEY` (fallback LLM)
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

## Knowledge Graph Architecture

Two graphs live in the DB:

### 1. Geographic Hierarchy (containment tree)

`country → state → city → place`

Encoded via `places.node_kind` + `places.parent_place_id`.

`node_kind` values: `country`, `state`, `city`, `place`

T1 cities live in `places` with `node_kind=city`, `tier=1`.

### 2. Traveler Orbit (directed reachability graph)

`T1 hub → T2/T3 spoke`

Encoded in the `hub_spokes` table.

Tier lives on the **relationship**, not on the `places` entity. A place can be T2 from Manali and T3 from Kullu.

Tier semantics:

- **T1**: destination hub city (stored in `places` as `node_kind=city`)
- **T2**: well-known hotspot, most tourists visit it from the hub
- **T3**: hidden gem, rewarding but not in every guidebook

## Edge Functions

### `functions/autocomplete/index.ts`

- `GET /functions/v1/autocomplete?q=<query>`
- Calls Google Places Autocomplete (India-restricted)
- Returns `[{place_id, name, secondary_text}]`

### `functions/search_places/index.ts`

- `POST /functions/v1/search_places`
- Body: `{place_id?, query?}`
- Response: array of `places` rows

Behavior:
1. Look up by `google_place_id` in DB cache
2. If miss → Google Place Details → normalize → upsert
3. If no `place_id` → DB text search → Google Text Search fallback
4. After upsert: calls `linkSpokeToNearestHub()` fire-and-forget
   - finds nearest T1 city in same state/country within 80km
   - estimates `travel_time_seconds = (distanceKm / 40) * 3600`
   - upserts into `hub_spokes` if `node_kind=place` and `tier` in (2,3)

### `functions/region_populate/index.ts`

- `POST /functions/v1/region_populate`
- Body: `{hub_place_id, force_refresh?, search_radius_km?, max_travel_time_s?, transport_mode?}`
- Defaults: `search_radius_km=150`, `max_travel_time_s=14400` (4hr), `transport_mode=driving`

This is a **DB population utility**, not a user-facing trip planning function. Call it to seed spoke data for a hub city.

Pipeline:
1. Check `hub_population_status` cache (terminal statuses valid for 90 days; force_refresh enforces 6hr cooldown)
2. Set status → `pending`
3. Call LLM (`classifySpokes`) → list of `{name, tier, reason}`
4. Google Text Search to resolve each name → `place_id + coords`
5. Proximity dedup at 500m radius (removes duplicate physical places)
6. Google Distance Matrix to get real road travel times (batched 25 at a time, transit fallback for `NOT_FOUND`)
7. Filter by `max_travel_time_s`
8. Google Place Details → `enrichPlaceDetails` → upsert into `places`
9. Filter ineligible spokes (`isSpokeEligible`): excludes admin areas, routes, `node_kind≠place`
10. Upsert into `hub_spokes`
11. Update `hub_population_status` → `populated` or `partial`, with `expires_at = NOW() + 90 days`

Response: `{status, hub, spokes: [{id, name, tier, travel_time_seconds, distance_km}]}`

## Shared Helpers

### `functions/_shared/env.ts`

- `getGooglePlacesApiKey()`, `requireGooglePlacesApiKey()`
- `getOpenAIApiKey()`, `getGroqApiKey()`
- Reads from `Deno.env.get()` first, falls back to `.env.local` file parse

### `functions/_shared/llm.ts`

- `classifySpokes(hubName, country, state) → LLMSpoke[]`
- Tries OpenAI `gpt-4o-mini`, falls back to Groq `llama-3.3-70b-versatile`
- Both use OpenAI-compatible API format with `response_format: {type: "json_object"}`
- System prompt: T2=hotspot, T3=hidden gem, excludes hotels/restaurants/transit/malls/admin, traveler logic over admin district boundaries

### `functions/_shared/place_enrichment.ts`

- `enrichPlaceDetails()` — normalizes Google Place Details payload into `places` schema
- Determines `node_kind`, `tier`, `popularity_score`, hierarchy descriptors
- Used by `region_populate`; partially adopted by `search_places`

### `functions/_shared/google_helper.ts`

- Extracts `city`, `state`, `country` from Google address components

### `functions/_shared/supabase_client.ts`

- Creates Supabase Edge Function client (requires `SUPABASE_URL`, `SUPABASE_ANON_KEY`)

### `functions/_shared/http.ts`

- HTTP response helpers

## Database Schema

### `places`

Core table. Fields: `id`, `google_place_id`, `name`, `description`, `tier`, `node_kind`, `parent_place_id`, `latitude`, `longitude`, `location` (geography Point 4326), `city`, `state`, `country`, `rating`, `popularity_score`.

### `hub_spokes`

Traveler Orbit edges. Fields: `hub_place_id` (T1), `spoke_place_id`, `tier` (2|3), `travel_time_seconds`, `distance_km`, `transport_mode`. Unique on `(hub_place_id, spoke_place_id, transport_mode)`.

### `hub_population_status`

Agent run cache. Fields: `hub_place_id`, `status` (pending/populated/partial/failed), `spoke_count`, `confidence`, `error_message`, `search_radius_km`, `max_travel_time_s`, `populated_at`, `updated_at`, `expires_at`.

Terminal statuses (`populated`, `partial`) are valid for 90 days. `force_refresh=true` bypasses cache but enforces 6hr cooldown.

### Other tables (schema exists, not fully wired)

`trips`, `trip_stops`, `trip_segments`, `route_options`, `route_nodes`, `trip_progress`, `hub_connections`, `place_connections`, `place_visit_profiles`

## Migrations Summary

- `20260310174115_initial_schema.sql` — base schema
- `20260310192842_add_places_geospatial_index.sql` — PostGIS point + GIST index
- `20260310213435_fix_places_schema.sql` — tier nullable, google_place_id unique
- `20260417143000_support_place_hierarchy_nodes.sql` — node_kind, hierarchy uniqueness
- `20260508100000_add_hub_spokes_and_population_status.sql` — hub_spokes + hub_population_status
- `20260509100000_add_hub_population_expires_at.sql` — expires_at on hub_population_status

After any new migration: run `supabase db reset` then regenerate types:

```
supabase gen types typescript --local > ../types/database.types.ts
```

Note: `hub_spokes` and `hub_population_status` were added after the last type generation. Until types are regenerated, local type definitions in `region_populate/index.ts` (`HubPopulationStatusRow`, `HubPopulationStatusInsert`) bridge the gap.

## Important Design Decisions

**Mountain road problem**: straight-line distance ≠ travel time (30km can be 3hr in Himachal Pradesh). Distance Matrix API is the truth check — not LLM estimates. LLM only suggests place names; Google resolves coordinates and travel times.

**Traveler logic over administrative geography**: Kasol is a T1 city, not a T2 spoke of Manali, even though it's in Kullu district. `EXCLUDED_SPOKE_PRIMARY_TYPES` + `isSpokeEligible()` prevent admin areas and other hubs from leaking into spoke lists.

**Tier on relationship, not entity**: a mountain pass is T2 from one hub and T3 from another. `hub_spokes.tier` encodes this correctly.

**Transit fallback**: Google Distance Matrix returns `NOT_FOUND` for driving on islands/ferries. `batchDistanceMatrix()` retries those destinations with `transit` mode.

**Auto-linking on search**: when a user finds a new place via `search_places`, `linkSpokeToNearestHub()` automatically upserts it into `hub_spokes` if a nearby T1 city is found (within 80km, haversine estimate).

## Useful Commands

From repo root:

```
supabase start
supabase db reset
supabase functions serve region_populate --no-verify-jwt --env-file .env.local
supabase functions serve search_places --no-verify-jwt --env-file .env.local
supabase functions serve autocomplete --no-verify-jwt --env-file .env.local
supabase gen types typescript --local > types/database.types.ts
```

The `--env-file .env.local` flag is required for LLM keys (`OPENAI_API_KEY`, `GROQ_API_KEY`) — Deno does not auto-load `.env.local`.

## Testing

`tests/` covers `place_enrichment.ts` helper logic. No end-to-end HTTP function tests exist yet.

To manually test `region_populate` locally:

```
curl -X POST http://127.0.0.1:54321/functions/v1/region_populate \
  -H "Content-Type: application/json" \
  -d "{\"hub_place_id\":\"<uuid>\",\"force_refresh\":true}"
```

Use `force_refresh: true` to bypass the 90-day cache during development.

## Agent Guidance

- `search_places` and `region_populate` are the two live backend flows. All else is schema intent or prototype.
- When adding migrations: update `types/database.types.ts` after `db reset`.
- Do not add `max_travel_time_s` or `search_radius_km` to the `search_places` contract — those are `region_populate` concerns only.
- Do not conflate `region_populate` with trip planning. It seeds the DB; trip planning reads from it.
- Keep `hub_spokes.tier` as the canonical tier for spoke classification. Do not use `places.tier` for this.
- The autocomplete function is intentionally India-restricted (`components=country:in`). Global expansion requires removing that constraint.
