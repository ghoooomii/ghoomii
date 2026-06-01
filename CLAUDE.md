# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Documentation Workflow

- When asked to update CLAUDE.md, also check for and update any nested CLAUDE.md files (e.g., backend/, mobile/, supabase/)
- Use `claude-md-imporover` skill to update any CLAUDE.md files.
- Always commit and push documentation changes after completion unless told otherwise
- Preserve existing skill hooks and custom command references when rewriting docs
-

## Planning Documents

- When asked for a 'plan', 'spec', or 'design doc', create a markdown file in /docs/plans/ rather than running implementation commands
- Confirm file location with user before creating new directories
- Default to documentation-first; do not start executing the plan until explicitly approved

## Testing & Verification

- After implementing multi-file features, run live/integration tests to verify behavior end-to-end
- For Supabase edge function changes, verify the deployed function works before declaring done
- Self-check for edge cases (overflow, limits, empty states) during implementation, not after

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
supabase gen types typescript --local 2>/dev/null > types/database.types.ts  # regenerate after migrations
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

Required in `supabase/.env.local`:

```
GOOGLE_PLACES_API_KEY=...
SUPABASE_URL=...
SUPABASE_ANON_KEY=...
SUPABASE_SERVICE_ROLE_KEY=...  # required by place_photo for storage uploads — get from `supabase status` (Secret key)
OPENAI_API_KEY=...       # primary LLM — gpt-5.4-mini for classifySpokes, gpt-4o-mini for classifyHubs
GROQ_API_KEY=...         # fallback LLM (llama-3.3-70b-versatile)
```

Pass it explicitly when serving functions — Deno does not pick it up automatically:

```sh
supabase functions serve --env-file supabase/.env.local
```

The Google Places API key is currently hardcoded in `_shared/env.ts` for local dev. OpenAI and Groq keys are read via `Deno.env.get()` so they require `--env-file`.

Also enable these APIs in Google Cloud Console:

- Places API
- Distance Matrix API (required for `region_populate` travel time validation)
- Geocoding API (fallback resolution when Text Search returns no result)
- Maps SDK for Android + Maps SDK for iOS (required for `google_maps_flutter` in the mobile app)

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
  → LLM (OpenAI gpt-5.4-mini primary → Groq llama-3.3-70b fallback) → exhaustive place list + tiers (min 25, 150-200km radius)
  → Google Text Search → resolve to place_id + coords, filter excluded types
  → Google Geocoding API fallback for places Text Search can't find
  → proximity dedup (500m radius)
  → Google Distance Matrix (batched 25, transit fallback for islands/ferries)
  → filter by max_travel_time_s (default 14400s = 4hr)
  → Google Place Details → enrichPlaceDetails() → upsert places
  → upsert hub_spokes
  → update hub_population_status
```

**Flow 3: T1 hub discovery (backend utility)**

```
POST /functions/v1/region_discover  { parent_place_id, force_refresh? }
  → check hub_discovery_status (cache, TTL 90 days, 6hr cooldown)
  → LLM classifyHubs() → list of T1 city names for a country/state
  → Google Text Search → resolve each city → filter excluded types (NOT "political"/"locality")
  → Google Place Details → enrichPlaceDetails() → validate node_kind=city
  → upsert places with node_kind=city, tier=1, is_anchor=true, parent_place_id set explicitly
  → update hub_discovery_status → "populated" (≥3 hubs) or "partial"

POST /functions/v1/region_children  { parent_place_id, node_kind: "state"|"city" }
  → query places WHERE parent_place_id=? AND node_kind=?
  → if empty + city: triggers discoverHubs() inline, re-queries
  → if empty + state: returns { status: "needs_discovery", children: [] }
```

**Flow 4: T1→T1 connections (backend utility)**

```
POST /functions/v1/hub_connections_populate  { country?, force_refresh? }
  → PostGIS RPC get_hub_pairs_within_distance(2000km, country?)
  → skip pairs with existing hub_connections rows (unless force_refresh)
  → Google Distance Matrix (batched 25, driving mode)
  → travel_time_minutes = Math.round(durationSeconds / 60)
  → upsert both A→B and B→A rows into hub_connections
  → return { pairs_processed, pairs_inserted, pairs_skipped }
```

**Flow 5: Trip generation (read-only)**

```
POST /functions/v1/trip_generate  { root_place_id, start_place_id, days, travel_month?, include_place_ids?, exclude_place_ids? }
  → scope_walker: root → T1 hub cities (country→states→cities, state→child-cities or state-itself-if-has-spokes, city directly)
  → batch fetch hub_spokes + place coords/seasonal data for all hubs (5 total DB queries, no N+1)
  → hub_sequencer: greedy nearest-neighbor over hub_connections.travel_time_minutes
  → day_allocator:
       is_manually_closed=true or closed_months contains travel_month → unscheduled[reason: "closed"]
       best_months set but doesn't contain travel_month → scheduled with is_off_season: true
       transit day injected when inter-hub travel_time_minutes > 240
       spokes split into N/E/S/W compass quadrants per hub (bearingDeg from _shared/geo.ts)
       within each quadrant: T2 NN-ordered first, then T3 NN-ordered
       8hr day budget (28800s); overflow → unscheduled[reason: "no_capacity"]
       include_place_ids bypass budget; exclude_place_ids skip + omit from unscheduled
  → return { days: [...], unscheduled: [...] }
No external API calls. No DB writes. No LLM calls.
```

## Key Files

| File                                                       | Role                                                                                |
| ---------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| `mobile/lib/models/trip_models.dart`                       | Trip data models (ItineraryDay, ItineraryPlace, StartDayScreenArgs, screen arg bags) |
| `mobile/lib/services/trip_service.dart`                    | Trip HTTP service — trip_generate + region_children                                 |
| `mobile/lib/features/plan/plan_trip_screen.dart`           | TripSetupScreen — days + start location                                             |
| `mobile/lib/features/navigation/start_day_screen.dart`     | StartDayScreen — day map (Google Maps), custom canvas markers, polyline, stop list   |
| `mobile/lib/features/navigation/live_navigation_screen.dart` | LiveNavigationScreen — manual advance nav; tracks stop index, updates map + markers  |
| `mobile/lib/features/completion/location_reached_screen.dart` | LocationReachedScreen — arrived screen; shows place photo + memory field; pops on Continue |
| `mobile/lib/features/completion/day_summary_screen.dart`   | DaySummaryScreen — real stats; "Start Day N →" or "Finish Trip" based on remaining days |
| `mobile/lib/features/itinerary/trip_itinerary_screen.dart` | ItineraryScreen — day accordion + regenerate; "Let's Go →" passes StartDayScreenArgs |
| `mobile/lib/features/plan/place_scope_screen.dart`         | PlaceScopeScreen — hub child checkbox picker                                        |
| `mobile/lib/features/plan/add_place_screen.dart`           | AddPlaceScreen — place search → add to trip                                         |
| `mobile/lib/core/router/app_router.dart`                   | All routes + auth redirect guard (`GoRouterAuthNotifier`)                           |
| `mobile/lib/core/config/api_config.dart`                   | Backend host config (Android: `10.0.2.2`, others: `127.0.0.1`)                      |
| `mobile/lib/core/config/app_config.dart`                   | Supabase URL + anon key                                                             |
| `mobile/lib/core/providers/auth_providers.dart`            | `currentUserProvider`, `userProfileProvider`, `savedTripsProvider`                  |
| `mobile/lib/services/auth_service.dart`                    | Supabase auth — signUp, signIn, signOut                                             |
| `mobile/lib/services/user_profile_service.dart`            | Fetch/update `user_profiles`; `completeOnboarding()`                               |
| `mobile/lib/features/auth/login_screen.dart`               | Login screen — email/password                                                       |
| `mobile/lib/features/auth/signup_screen.dart`              | Signup screen — name/email/password                                                 |
| `mobile/lib/features/onboarding/onboarding_flow.dart`      | 3-page onboarding — home city (single), travel style (max 3), persona (multi)      |
| `mobile/lib/services/location_service.dart`                | HTTP service — autocomplete + search_places                                         |
| `supabase/functions/autocomplete/index.ts`                 | Autocomplete via Google, India-only                                                 |
| `supabase/functions/search_places/index.ts`                | Place lookup + auto-link to hub                                                     |
| `supabase/functions/region_populate/index.ts`              | Hub population pipeline (LLM + Google + DM)                                         |
| `supabase/functions/_shared/place_enrichment.ts`           | Place normalization, tier scoring, node classification                              |
| `supabase/functions/_shared/llm.ts`                        | OpenAI + Groq LLM helpers: `classifySpokes` (T2/T3) + `classifyHubs` (T1 discovery) |
| `supabase/functions/_shared/discover_hubs.ts`              | Core T1 discovery logic shared by `region_discover` + `region_children`             |
| `supabase/functions/region_discover/index.ts`              | T1 hub discovery for a country/state (LLM + Google)                                 |
| `supabase/functions/region_children/index.ts`              | Fetch cached children; triggers discovery if city list empty                        |
| `supabase/functions/hub_connections_populate/index.ts`     | T1→T1 travel times via Distance Matrix + PostGIS pre-filter                         |
| `supabase/functions/trip_generate/index.ts`                | Trip generation handler + orchestration                                             |
| `supabase/functions/trip_generate/scope_walker.ts`         | root_place_id → T1 hub list                                                         |
| `supabase/functions/trip_generate/hub_sequencer.ts`        | Greedy NN over hub_connections                                                      |
| `supabase/functions/trip_generate/direction_clusterer.ts`  | N/E/S/W compass cluster per hub                                                     |
| `supabase/functions/trip_generate/nearest_neighbor.ts`     | Haversine NN ordering within cluster                                                |
| `supabase/functions/trip_generate/day_allocator.ts`        | Day budget + transit injection; serialises `latitude`/`longitude` per place         |
| `supabase/functions/trip_generate/llm_reorder.ts`          | ORPHANED — no longer imported; safe to delete                                       |
| `supabase/functions/_shared/geo.ts`                        | `haversineDistance` + `bearingDeg`                                                  |
| `supabase/functions/_shared/env.ts`                        | API key readers for Google, OpenAI, Groq                                            |
| `types/database.types.ts`                                  | Generated TS types — regenerate after every migration                               |

## Schema: Key Tables

| Table                                    | Purpose                                                                              |
| ---------------------------------------- | ------------------------------------------------------------------------------------ |
| `places`                                 | All place entities — node_kind, tier, best_months[], closed_months[], is_manually_closed |
| `hub_spokes`                             | Traveler orbit graph — T1 → T2/T3 with travel_time_seconds, tier on relationship     |
| `hub_population_status`                  | Agent run state per T1 hub — status, spoke_count, confidence, expires_at (90d TTL)   |
| `hub_connections`                        | T1 → T1 inter-city routing — `travel_time_minutes` (minutes, not seconds)            |
| `hub_discovery_status`                   | Cache table for `region_discover` runs per country/state — TTL 90 days, 6hr cooldown |
| `trips` / `trip_stops` / `trip_segments` | Trip planning schema (exists, not yet wired)                                         |

## Reality Checks

- **Auth trigger `search_path`**: `handle_new_user` trigger runs in the `auth` schema. Always define it with `SET search_path = public` or it can't find `user_profiles` and signup fails with "database error saving new user".
- **Router redirect timing**: `userProfileProvider` is async. On login/signup the redirect fires before the profile loads — `.value` is null during `AsyncLoading`. Fix: `ref.listen(userProfileProvider, ...)` in `GhoomiiApp.build` calls `_authNotifier.refresh()` when data arrives, re-triggering redirect.
- **Onboarding redirect loop**: After `completeOnboarding()`, always call `ref.invalidate(userProfileProvider)` before navigating to home. Without it, the stale cached profile (with `onboarding_complete = false`) causes the redirect to loop back to onboarding.
- **Auth reads in onboarding**: Use `Supabase.instance.client.auth.currentUser` directly — not `ref.read(currentUserProvider)`. The Riverpod stream provider returns null right after signup until the auth stream emits.
- `api_config.dart` declares a `placeDetails` getter. No matching Edge Function exists — calling it returns 404.
- `place_enrichment.ts` is used by both `search_places` and `region_populate`.
- Flutter tests (`mobile/test/widget_test.dart`) are still the default counter smoke test.
- Deno tests cover `place_enrichment.ts` only, not HTTP Edge Function behavior.
- Duplicate test paths: `tests/_helpers.tests/` and `supabase/tests/_heler.tests/` (typo in second).
- `hub_connections` is now populated by `hub_connections_populate`. Trip planning tables (`trips`, `trip_stops`, `trip_segments`) still not wired.
- `linkSpokeToNearestHub` in `search_places` uses haversine-estimated travel time (40 km/h effective speed), not Distance Matrix. Approximate but sufficient for discovery.
- `search_places` uses a two-pass DB lookup: hierarchy nodes (country/state/city) matched by name only; POIs matched by name/city/locality. Never match POIs on state/country field — returns wrong results (e.g. all India places when searching "India").
- Both `hub_connections.travel_time_seconds` and `hub_spokes.travel_time_seconds` are **seconds**. All time values in the system are seconds.
- `EXCLUDED_HUB_PRIMARY_TYPES` in `discover_hubs.ts` intentionally omits "political" and "locality" — Google returns city results with those types.
- Some states are also traveler destinations (e.g. Goa). `search_places` will always reset their `node_kind` to `state` via `classifyNodeKind`. This is fine: `scope_walker` checks `hub_spokes` presence before walking to child cities, and `region_populate` no longer requires `node_kind=city`. Populate these with `region_populate` and trips will work regardless of `node_kind`.

## Schema Changes

After any migration:

```sh
supabase db reset
supabase gen types typescript --local 2>/dev/null > types/database.types.ts
```

Never skip `gen types` — the Supabase `.from()` call is strictly typed and will throw TypeScript errors for unknown tables.

## What Is Not Built Yet

- Backend utility UIs (region_populate, region_discover, hub_connections_populate) — curl only
- State-level discovery (country → states) — `region_children` returns `needs_discovery` for states; no agent yet
- Trip auto-save after generation — `trips` + `itinerary_json` not written yet; `savedTripsProvider` returns empty
- "Continue Trip" on home screen — no saved trip state; closing app mid-trip loses progress
- Memory saving on `LocationReachedScreen` — text field exists but writes nothing
- `LiveNavigationScreen` GPS tracking — manual advance only ("Arrived" button)
