# Session Handoff
_Generated: 2026-05-12_

## Goal
Refine the trip itinerary UX around place removal and the "Recommended Places" feature in `AddPlaceScreen`. The recommended section surfaces unscheduled places from `trip_generate` so users can force-add them. Place removal should not trigger auto-fill from unscheduled places — the freed slot stays empty until the user explicitly adds something.

## Current State
**Done and working:**
- `llm_reorder.ts` deleted — it was orphaned and safe to remove.
- `_removePlace` no longer calls `_regenerate()`. It updates local state only: removes the place from the itinerary day, adds it back to the unscheduled list (so it reappears in recommendations), and adds its ID to `excludeIds`.
- `_openAddPlace` (the `+` button flow) excludes all currently-unscheduled places during regeneration to prevent auto-fill. After regeneration, it merges the preserved recommendations back into the new itinerary's unscheduled list — filtering out anything that got scheduled — so the recommendations list stays populated for subsequent adds.
- `flutter analyze` passes with no new errors.

**Known issues / not yet tested on device:**
- The add-place flow (tapping `+` from recommendations) was previously reported as not adding to the itinerary. Root cause was not conclusively identified — candidates were: (a) place has `reason: "closed"` which the backend hard-excludes regardless of `include_place_ids`, (b) `_regenerate` throwing silently. Worth verifying on device with a `no_capacity` place.

## Files Being Edited
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — `_removePlace` and `_openAddPlace` rewritten (see Current State above)

## What We Tried That Failed
- **First fix for auto-fill on remove** — added all current unscheduled IDs to `excludeIds` before calling `_regenerate()`. This prevented auto-fill but also caused the recommendations screen to go empty, because the backend omits excluded places from its `unscheduled` response entirely. Reverted.

## Next Step
Test on device:
1. Generate an itinerary.
2. Remove a place — confirm no new place auto-fills the slot, and the removed place reappears in the Recommended section when you open Add Place.
3. Tap `+` on a recommended place — confirm it gets added to the itinerary without other unscheduled places also appearing.
4. If step 3 still fails, check: (a) does an error banner appear? (b) what is the `reason` of the place being added — if `"closed"`, the backend refuses it by design.

## Additional Context
- Local stack: `supabase functions serve --env-file supabase/.env.local` (port 54321). Always pass `--env-file`.
- Android emulator uses `10.0.2.2` as backend host; others use `127.0.0.1` — handled in `api_config.dart`.
- `trip_generate` is read-only (no DB writes, no external API calls). `include_place_ids` bypass the day budget but `is_manually_closed` and `closed_months` still hard-exclude regardless.
- `classifyHubs` in `_shared/llm.ts`: Groq is primary, OpenAI (`gpt-4o-mini`) is fallback — opposite of what CLAUDE.md documents. CLAUDE.md is out of sync on this point.
- `classifySpokes`: OpenAI (`gpt-5.4-mini`) is primary, Groq is fallback.
- `hub_connections.travel_time_minutes` is **minutes**; `hub_spokes.travel_time_seconds` is **seconds** — never mix.
- `backend/` at the repo root is dead/incomplete — ignore it.
- Pre-existing analyze warnings in `location_details_screen.dart`, `location_search_screen.dart`, and `trip_service.dart` are not blockers.
