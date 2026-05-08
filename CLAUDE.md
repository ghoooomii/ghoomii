# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Repo Is

Ghoomii is a travel app. Active product areas:

- `mobile/` — Flutter frontend
- `supabase/` — Supabase Postgres + Deno Edge Functions (the real backend)

`backend/` at the root is **incomplete and not active**. Ignore it.

## Commands

From repo root:

```sh
supabase start                          # start local Supabase stack (requires Docker)
supabase db reset                       # apply all migrations fresh + reloads schema cache
supabase functions serve --env-file .env.local   # serve all functions with env vars
supabase gen types typescript --local > types/database.types.ts  # regenerate after migrations
```

Always run `supabase gen types` after schema changes — the Supabase client is strictly typed against `database.types.ts` and will error on unknown tables.

From `mobile/`:

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

Run a single Deno test:

```sh
deno test supabase/tests/_helpers.tests/place_enrichment_test.ts
```

## Local Ports

- `54321` — Edge Functions / API
- `54322` — Postgres
- `54323` — Studio

## Environment Variables

Required in `.env.local` at repo root:

```
GOOGLE_PLACES_API_KEY=...
SUPABASE_URL=...
SUPABASE_ANON_KEY=...
OPENAI_API_KEY=...       # primary LLM for region_populate
GROQ_API_KEY=...         # fallback LLM (llama-3.3-70b-versatile)
```

Pass `.env.local` explicitly when serving functions — Deno does not pick it up automatically:
```sh
supabase functions serve --env-file .env.local
```

The Google Places API key is currently hardcoded in `_shared/env.ts` for local dev. OpenAI and Groq keys are read via `Deno.env.get()` so they require `--env-file`.

Also enable these APIs in Google Cloud Console:
- Places API
- Distance Matrix API (required for `region_populate` travel time validation)

## Architecture

### Two Knowledge Graphs

The backend maintains two overlapping graphs:

**Graph 1: Geographic Hierarchy** (containment, tree structure)
```
India → Himachal Pradesh → Manali
country → state → city (T1)
Stored via: node_kind + parent_place_id on places table
Populated by: Google administrative types, no AI needed
```

**Graph 2: Traveler Orbit** (reachability, directed graph)
```
Manali → Rohtang Pass  (T2, 51km, 6220s driving)
Manali → Solang Valley (T2, 12km, 1679s driving)
Manali → Gulaba Viewpoint (T3, 13km, 1901s driving)
Stored in: hub_spokes table
Populated by: region_populate Edge Function
```

### Tier System

- **T1** — destination cities (node_kind=city). Where travelers base themselves.
- **T2** — hotspots. Well-known must-visit attractions around a T1 hub.
- **T3** — hidden gems. Less known, rewarding for curious travelers.
- Tier lives on the **relationship** (`hub_spokes.tier`), not the place entity. The same place can be T2 from one hub and T3 from another.
- country/state nodes have no tier.

### Live End-to-End Flows

**Flow 1: Place search (fully wired)**
```
LocationSearchScreen
  → autocomplete:     GET /functions/v1/autocomplete?q=...
  → search_places:    POST /functions/v1/search_places
       → cache check → Google Place Details → enrichPlaceDetails()
       → upsert into places
       → linkSpokeToNearestHub() — auto-links to nearest T1 anchor
  → LocationDetailsScreen
```

**Flow 2: Hub population (backend utility)**
```
POST /functions/v1/region_populate  { hub_place_id, force_refresh? }
  → check hub_population_status (cache, TTL 90 days, 6hr cooldown on force_refresh)
  → LLM (OpenAI gpt-4o-mini → Groq fallback) → candidate names + tiers
  → Google Text Search → resolve to place_id + coords, filter excluded types
  → proximity dedup (500m radius)
  → Google Distance Matrix (batched 25, transit fallback for islands/ferries)
  → filter by max_travel_time_s (default 14400s = 4hr)
  → Google Place Details → enrichPlaceDetails() → upsert places
  → upsert hub_spokes
  → update hub_population_status
```

## Key Files

| File | Role |
|------|------|
| `mobile/lib/core/router/app_router.dart` | All routes |
| `mobile/lib/core/config/api_config.dart` | Backend host config (Android: `10.0.2.2`, others: `127.0.0.1`) |
| `mobile/lib/services/location_service.dart` | Only HTTP service wired to backend |
| `supabase/functions/autocomplete/index.ts` | Autocomplete via Google, India-only |
| `supabase/functions/search_places/index.ts` | Place lookup + auto-link to hub |
| `supabase/functions/region_populate/index.ts` | Hub population pipeline (LLM + Google + DM) |
| `supabase/functions/_shared/place_enrichment.ts` | Place normalization, tier scoring, node classification |
| `supabase/functions/_shared/llm.ts` | OpenAI + Groq LLM helper for spoke classification |
| `supabase/functions/_shared/env.ts` | API key readers for Google, OpenAI, Groq |
| `types/database.types.ts` | Generated TS types — regenerate after every migration |

## Schema: Key Tables

| Table | Purpose |
|-------|---------|
| `places` | All place entities (country/state/city/place), node_kind, tier |
| `hub_spokes` | Traveler orbit graph — T1 → T2/T3 with travel_time_seconds, tier on relationship |
| `hub_population_status` | Agent run state per T1 hub — status, spoke_count, confidence, expires_at (90d TTL) |
| `hub_connections` | T1 → T1 inter-city routing (schema exists, not yet populated) |
| `trips` / `trip_stops` / `trip_segments` | Trip planning schema (exists, not yet wired) |

## Reality Checks

- `mobile/lib/core/config/api_config.dart` declares a `placeDetails` endpoint. No matching Edge Function exists.
- `place_enrichment.ts` is used by both `search_places` and `region_populate`.
- Flutter tests (`mobile/test/widget_test.dart`) are still the default counter smoke test.
- Deno tests cover `place_enrichment.ts` only, not HTTP Edge Function behavior.
- Duplicate test paths: `tests/_helpers.tests/` and `supabase/tests/_heler.tests/` (typo in second).
- `hub_connections` (T1→T1 routing) and trip planning tables exist in schema but are not yet populated or wired to any Edge Function.
- `linkSpokeToNearestHub` in `search_places` uses haversine-estimated travel time (40 km/h effective speed), not Distance Matrix. Approximate but sufficient for discovery.

## Schema Changes

After any migration:
```sh
supabase db reset
supabase gen types typescript --local > types/database.types.ts
```

Never skip `gen types` — the Supabase `.from()` call is strictly typed and will throw TypeScript errors for unknown tables.

## What Is Not Built Yet

- Flutter integration for `region_populate` (no call from app)
- Trip planning feature (start place + end place + days → itinerary)
- Day assignment logic (which spokes fit on which day given travel times)
- T1 discovery for a region/state (country/state level agent)
- T1→T1 routing via `hub_connections`
- Auth / user-scoped trips
