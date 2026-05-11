# Development Workflow Reference

## Local Supabase workflow

From the repository root:

1. Run `supabase start` to boot the local stack.
2. Run `supabase db reset` after migration changes so schema and seed data are reapplied.
3. Run `supabase functions serve <function-name> --no-verify-jwt` when iterating on a function that does not require JWT verification.

## Function registration

When adding a new function:

1. Create the folder under `supabase/functions/`.
2. Add a `[functions.<name>]` block to `supabase/config.toml`.
3. Set `entrypoint` to `./functions/<name>/index.ts`.
4. Set `verify_jwt` intentionally instead of copying blindly.

## Validation checklist

- Confirm the function serves locally.
- Confirm the configured method and payload shape match the intended frontend call.
- Confirm errors return JSON, not raw text.
- Confirm environment secrets are read from `Deno.env`.
- Confirm any migration-dependent logic works after `supabase db reset`.

## Frontend contract awareness

The Flutter app currently expects local edge functions at `http://10.0.2.2:54321/functions/v1/...`.

Current examples:

- `GET /functions/v1/autocomplete?q=<query>`
- `POST /functions/v1/search_places` with `{ "query": "..." }`

When adding a new endpoint, make sure the frontend service layer and `mobile/lib/core/config/api_config.dart` can be updated coherently.
