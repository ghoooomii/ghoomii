# Schema And Types Reference

## Source of truth

Use these files as the schema contract:

1. `supabase/migrations/`
2. `types/database.types.ts`

Do not infer table shape purely from frontend usage.

## Current database shape highlights

Core tables in the current schema include:

- `places`
- `hub_connections`
- `place_connections`
- `place_visit_profiles`
- `trips`
- `trip_stops`
- `trip_segments`
- `route_options`
- `route_nodes`
- `trip_progress`

## Relevant current backend behavior

- `search_places` reads and upserts `places`.
- `places` has a unique index on `google_place_id`.
- `places.location` is geospatial and backed by a GIST index from later migrations.
- The generated types expose `Database`, `Tables`, `TablesInsert`, and `TablesUpdate`.

## Query guidance

- Prefer the typed Supabase client from `_shared/supabase_client.ts`.
- Match inserts and updates to the generated types instead of building ad hoc loose objects when practical.
- Confirm `null` and required-field behavior from `types/database.types.ts` before writing insert logic.
- When writing cache or upsert logic, validate that conflict columns actually match indexes or constraints in migrations.

## Migration guidance

- Add a new migration whenever the API requires schema changes.
- Keep migration names specific to the behavioral change.
- If a new function depends on a new column or table, do not stop at function code; include the migration.
- After schema changes, regenerate or update `types/database.types.ts` before treating the backend work as complete.

## Data modeling guardrails

- Keep provider identifiers such as `google_place_id` stable and indexed when they are used for dedupe or sync.
- Normalize external provider data before storing it.
- Be explicit about derived fields such as distances, popularity, or ratings instead of mixing raw and derived meanings.
