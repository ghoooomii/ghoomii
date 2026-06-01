# CLAUDE.md — Supabase

Active backend for Ghoomii. Supabase Postgres + Deno Edge Functions.

## Live Flows

1. **`search_places`** — user-triggered place lookup (Google Places → Postgres)
2. **`place_photo`** — serves place images; checks `place-photos` Storage bucket first, fetches from Google + uploads on cache miss; requires `SUPABASE_SERVICE_ROLE_KEY`
3. **`region_populate`** — discovers T2/T3 spokes for a T1 hub (LLM + Google + Distance Matrix)
4. **`region_discover`** — discovers T1 hub cities for a country/state (LLM + Google)
5. **`region_children`** — fetches cached children; auto-triggers discovery if empty
6. **`hub_connections_populate`** — T1→T1 travel times (PostGIS + Distance Matrix)
7. **`trip_generate`** — day-by-day itinerary from seeded graph (read-only, no external APIs)

See `agent_docs/edge_functions.md` for full request/response specs.

## Directory Layout

- `config.toml` — Edge Function registration, local project config
- `migrations/` — schema evolution in order
- `functions/` — Edge Functions + `_shared/` helpers
- `tests/` — Deno unit tests for shared helpers only
- `snippets/` — ad hoc SQL scratch files
- `agent_docs/` — detailed docs: edge functions, schema, design decisions, dev workflow

## Local Runtime

Ports: `54321` API/Functions · `54322` Postgres · `54323` Studio · `54324` Inbucket

All Edge Functions run with `verify_jwt = false`.

Env vars in `supabase/.env.local`:
- `GOOGLE_PLACES_API_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY` — required by `place_photo` to upload to storage; get from `supabase status` (the "Secret" key)
- `OPENAI_API_KEY` (primary — gpt-5.4-mini for spokes, gpt-4o-mini for hubs), `GROQ_API_KEY` (fallback)

```sh
supabase functions serve --env-file supabase/.env.local
```

## Architecture

Two graphs in the DB:

**Geographic Hierarchy** (containment tree): `country → state → city → place`
Encoded via `places.node_kind` + `places.parent_place_id`.

**Traveler Orbit** (directed reachability): `T1 hub → T2/T3 spoke`
Encoded in `hub_spokes`. Tier lives on the **relationship**, not the entity.

Tier semantics: T1 = hub city · T2 = hotspot · T3 = hidden gem

## Key Invariants

- Both `hub_connections.travel_time_seconds` and `hub_spokes.travel_time_seconds` are **seconds** — all time values in the system are seconds.
- `scope_walker` is read-only — never triggers `region_discover` or `region_populate`
- `scope_walker`: when root is a state, checks `hub_spokes` first — if the state itself has spokes it's returned as a hub directly (handles state-as-destination like Goa). Falls through to child cities only if no spokes.
- `trip_generate` is read-only — no external API calls, no DB writes, no LLM calls
- `llm_reorder.ts` is orphaned — no longer imported by `trip_generate`. Safe to delete.
- `region_populate` accepts any place with valid coordinates as a hub — does NOT filter by `node_kind = 'city'`. `search_places` upserts always reset `node_kind` to what Google returns, so states like Goa remain `node_kind=state` but can still be populated.
- `region_populate` uses Geocoding API as fallback when Text Search returns no result for a candidate
- Run `supabase gen types typescript --local 2>/dev/null > types/database.types.ts` after every migration

## Schema Changes

```sh
supabase db reset
supabase gen types typescript --local 2>/dev/null > types/database.types.ts
```

See `agent_docs/schema.md` for table definitions and full migrations list.
See `agent_docs/design_decisions.md` for non-obvious design rationale.
See `agent_docs/dev_workflow.md` for seeding commands and dev tips.
