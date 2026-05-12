# Session Handoff
_Generated: 2026-05-12_

## Goal
Add a "Recommended Places" section to `AddPlaceScreen` (reachable from the trip itinerary page via the `+` icon in the app bar). The section surfaces places the backend LLM suggested but couldn't fit into the itinerary (`unscheduled` list from `trip_generate`), letting users tap `+` to force-include them. Manual search remains fully functional alongside it.

## Current State
**Done and working:**
- `AddPlaceScreen` now accepts `List<UnscheduledPlace> recommended`. When the search field is empty, it shows a "Recommended" section with all unscheduled places and a `+` button per row. Tapping `+` immediately pops back with `{id, name}` — no network call needed since the places already exist in the DB.
- When the user types, the recommended list hides and autocomplete results take over.
- `ItineraryScreen._openAddPlace` passes `_args.itinerary.unscheduled` as `extra` to the route.
- `app_router.dart` casts `state.extra as List<UnscheduledPlace>` and forwards it to `AddPlaceScreen`.
- `flutter analyze` passes with no new errors (6 pre-existing `info`-level warnings in unrelated files — not blockers).

**All unscheduled places are shown** regardless of reason (`no_capacity`, `unreachable`, `excluded`, `closed`). The backend handles what actually gets scheduled when the user adds one.

## Files Being Edited
- `mobile/lib/features/plan/add_place_screen.dart` — added `recommended` constructor param + recommended section UI; manual search unchanged
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — `_openAddPlace` now passes `_args.itinerary.unscheduled` as `extra`
- `mobile/lib/core/router/app_router.dart` — `add-place` route builder casts `state.extra` to `List<UnscheduledPlace>`

## Recent Backend Changes (last 2 commits — know before touching backend)
- **`_shared/llm.ts`** — `classifySpokes` prompt overhauled: minimum 25 places, exhaustive categories, `gpt-5.4-mini` (OpenAI) is now **primary** (Groq is fallback). `max_completion_tokens` raised to 8192.
- **`region_populate/index.ts`** — added Google Geocoding API fallback when Text Search can't resolve a place name.
- **`trip_generate/index.ts`** — LLM reorder pass removed entirely. `skip_llm_reorder` param gone. `llm_reorder.ts` is now orphaned (safe to delete).
- **`trip_itinerary_screen.dart`** — `day.tip` UI block removed (matches backend removing the reorder pass).
- **`trip_models.dart`** — `tip` field removed from `ItineraryDay`.

## What We Tried That Failed
Nothing failed this session — implementation was straightforward.

## Next Step
The recommended places feature is complete. No specific next task was agreed on. Good candidates based on project state:
1. **Test the feature on device** — run the local Supabase stack + Flutter, generate an itinerary, open Add Place, confirm the recommended section appears and adding a place triggers regeneration.
2. **Delete `llm_reorder.ts`** — it's orphaned (`trip_generate/llm_reorder.ts`) and noted as safe to remove in CLAUDE.md.
3. **Plan trip page `add-place` wiring** — the plan trip page's add place flow was explicitly left out of scope this session ("the one in plan trip page is fine for now").

## Additional Context
- Local stack: `supabase functions serve --env-file supabase/.env.local` (port 54321). Always pass `--env-file` — Deno doesn't pick it up automatically.
- Android emulator uses `10.0.2.2` as backend host; everything else uses `127.0.0.1` — handled in `api_config.dart`, never hardcode.
- `trip_generate` is read-only (no DB writes, no external API calls). `include_place_ids` bypass the day budget but `is_manually_closed` and `closed_months` still hard-exclude regardless.
- `hub_connections.travel_time_minutes` is **minutes**; `hub_spokes.travel_time_seconds` is **seconds** — never mix.
- `backend/` at the repo root is dead/incomplete — ignore it.
- Pre-existing analyze warnings in `location_details_screen.dart`, `location_search_screen.dart`, and `trip_service.dart` are not blockers and were not introduced this session.
