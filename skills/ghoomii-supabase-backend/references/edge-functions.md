# Edge Functions Reference

## Current project layout

- Each edge function lives in `supabase/functions/<function-name>/index.ts`.
- Shared code lives in `supabase/functions/_shared/`.
- `supabase/functions/import_map.json` is the shared import map for functions.
- Functions are explicitly registered in `supabase/config.toml`.

Current examples:

- `autocomplete`
- `search_places`

Current shared helpers:

- `http.ts` for JSON and error responses
- `supabase_client.ts` for the typed Supabase client
- `google_helper.ts` for Google address parsing
- `geo.ts` for distance calculation

## Handler pattern

Use `Deno.serve(async (req: Request) => { ... })` as the entrypoint.

Inside the handler:

1. Check the HTTP method early.
2. Parse input from query params or JSON body depending on the endpoint shape.
3. Validate required fields and minimum constraints.
4. Perform the main logic.
5. Return `jsonResponse(...)` for success or `errorResponse(...)` for failures.
6. Catch unexpected errors and log them once.

## Request design guidance

- Use `GET` for simple fetch or suggestion endpoints driven by query params.
- Use `POST` for search or mutation flows that require structured request bodies.
- Keep request payloads narrow and explicit.
- Return stable JSON shapes that the Flutter app can consume without guessing.

## Shared helper guidance

- Add to `_shared/http.ts` for reusable response formatting.
- Add to `_shared/supabase_client.ts` only for Supabase client setup, not business logic.
- Add provider-specific parsing or normalization to dedicated helpers such as `google_helper.ts`.
- Add domain utilities such as geo math to focused helper files.

## Known issues to avoid repeating

- `search_places` imports `parseCityStateCountry` but does not use it; avoid dead imports.
- `search_places` currently hardcodes a Google API key; new code should use environment variables only.
- The current code mixes good patterns with temporary shortcuts; use the good patterns as the baseline, not the shortcuts.
