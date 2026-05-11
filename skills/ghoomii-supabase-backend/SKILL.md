---
name: ghoomii-supabase-backend
description: Backend implementation guide for Ghoomii Supabase Edge Functions. Use when Codex needs to create or update APIs, request handling, database logic, external integrations, or shared helpers under `supabase/functions/`, especially when wiring new business logic that depends on Supabase tables, migrations, and local function serving.
---

# Ghoomii Supabase Backend

Use this skill for backend work that lives in Supabase Edge Functions, not the separate `backend/` directory.

## Working Rules

1. Treat `supabase/functions/` as the backend runtime surface for APIs and server-side logic.
2. Keep each API in its own function folder with `index.ts` as the entrypoint.
3. Reuse helpers from `supabase/functions/_shared/` before duplicating HTTP, Supabase client, geo, or provider logic.
4. Keep schema-aware logic aligned with `supabase/migrations/` and `types/database.types.ts`.
5. Prefer environment secrets through `Deno.env.get(...)`; do not hardcode provider keys.

## Implementation Checklist

1. Read [references/edge-functions.md](references/edge-functions.md) before creating or restructuring a function.
2. Read [references/schema-and-types.md](references/schema-and-types.md) before writing queries, inserts, upserts, or cross-table logic.
3. Read [references/dev-workflow.md](references/dev-workflow.md) before registering a function, running it locally, or changing migration-dependent behavior.
4. Add shared utilities to `_shared/` only when they are reusable across more than one function.
5. Keep handlers thin: validate input, call helpers or queries, shape the response, and return.

## Default Build Pattern

For a new API or backend logic endpoint:

1. Create `supabase/functions/<function-name>/index.ts`.
2. Validate request method, parse inputs, and fail fast with a consistent JSON error.
3. Put reusable logic in `_shared/` helpers when the code is not specific to one handler.
4. Query or mutate Supabase using the typed shared client where possible.
5. Register the function in `supabase/config.toml`.
6. If schema changes are required, add a migration and make sure generated types stay in sync with the new logic.

## Guardrails

- Do not put new backend API logic in `backend/` when the target is a Supabase Edge Function.
- Do not hardcode secrets or provider API keys in source files.
- Do not scatter duplicate response helpers or duplicate Supabase client creation across function folders.
- Do not couple a function to undocumented schema assumptions; confirm them from migrations or generated types.
- Do not skip local validation of request shape, failure paths, and config registration.
