# Session Handoff
_Generated: 2026-05-12_

## Goal

Build the **Trip Start Page** (`StartDayScreen`) for the Ghoomii travel app — wiring it with real Day 1 itinerary data from `trip_generate`, replacing the hardcoded skeleton with a live Google Maps view, custom canvas-drawn markers (T2/T3 differentiated), a straight-line polyline connecting stops, and a scrollable stop list showing travel time + distance per place. This is spec 04 (`/.claude/specs/04-trip-start-page.md`) on the `features/trip-start` branch.

## Current State

**Working:**
- `StartDayScreen` receives real `ItineraryDay` data via `StartDayScreenArgs` passed from `ItineraryScreen`'s "Let's Go →" button
- Google Maps renders with the hub centered, polyline connecting hub → P1 → P2 → ... Pn (single path, confirmed working)
- Custom canvas-drawn markers implemented and working:
  - Hub → blue diamond with "H"
  - T2 stops → solid blue filled circle with stop number
  - T3 stops → white circle with coral border + stop number
- Markers just resized from 52px → 32px (user said they were too big — this is the last change, not yet tested)
- Stop list below map shows hub row + place rows with tier badge, travel time, and distance
- "Let's Go →" button in `ItineraryScreen` is disabled when all days are transit
- `trip_generate` backend now returns `latitude`/`longitude` on each place and hub in the response
- `google_maps_flutter: ^2.9.0` added to pubspec, Maps API key wired in AndroidManifest + iOS AppDelegate

**Not yet committed (last 2 changes):**
- Marker resize (52px → 32px) in `start_day_screen.dart`
- User has not confirmed the resize looks correct yet

**Pending / Not started:**
- `LiveNavigationScreen` (`/live-nav`) — still a skeleton, "Start →" button lands here
- Home screen "Continue Day 2" prompt for returning users
- Option D (PNG asset markers for T2/T3) noted for later

## Files Being Edited

- `mobile/lib/features/navigation/start_day_screen.dart` — full rewrite complete; last change was marker size reduction (32px canvas, 10pt font). Uses `dart:ui` PictureRecorder for canvas markers, `StatefulWidget` for async marker build + GoogleMapController
- `mobile/lib/models/trip_models.dart` — added `latitude`/`longitude` to `ItineraryPlace`, `hubLatitude`/`hubLongitude` to `ItineraryDay`, added `StartDayScreenArgs` class
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — "Let's Go →" wired with `_firstNonTransitDay` getter + `StartDayScreenArgs`; `CustomButton.onPressed` now accepts `VoidCallback?`
- `mobile/lib/shared/widgets/buttons.dart` — `onPressed` changed from `VoidCallback` to `VoidCallback?` to support disabled state
- `mobile/lib/core/router/app_router.dart` — `/start-day` route updated to cast `state.extra as StartDayScreenArgs`
- `mobile/pubspec.yaml` — `google_maps_flutter: ^2.9.0` added
- `mobile/android/app/src/main/AndroidManifest.xml` — Maps API key added (real key filled in by user)
- `mobile/ios/Runner/AppDelegate.swift` — `GMSServices.provideAPIKey(...)` added with real key
- `supabase/functions/trip_generate/day_allocator.ts` — `spokeToPlace()` now includes `latitude`/`longitude`; type definition updated

## What We Tried That Failed

- **Bearing-sort + closing loop on polyline** — Sorted places clockwise by bearing from hub and added hub at end to close the loop. This made the path look like individual spokes radiating from the hub because the closing segment (last place → hub) crossed other segments. Reverted to simple sequential chain without closing.
- **Hot reload for polyline fix** — Polyline changes weren't reflected after hot reload because `GoogleMapController` caches state. Always needs full restart (`R`) for map changes.
- **52px marker size** — Too large, looked out of place. Reduced to 32px.

## Next Step

**Confirm the 32px marker resize looks good on device**, then commit:
```sh
git add mobile/lib/features/navigation/start_day_screen.dart
git commit -m "feat: resize map markers to 32px for cleaner map look"
git push -u origin features/trip-start
```
Note: previous push attempts used `git push -u features/trip-start` (wrong — missing `origin`). Correct command is `git push -u origin features/trip-start`.

After commit, the natural next feature is **LiveNavigationScreen** (`/live-nav`) — spec 05. Use `/create-spec-ghoomii` to create the spec before implementing. The "Start →" button in `StartDayScreen` already navigates there.

## Additional Context

- **Branch:** `features/trip-start` (based off `dev`, not `main`)
- **Coworker's branch:** `features/drag-drop` — working in parallel, base off `dev` when merging
- **Existing specs:** `.claude/specs/01` through `04`. Next spec would be `05-live-navigation.md`
- **Backend is local only:** `supabase functions serve --env-file supabase/.env.local` must be running for `trip_generate` to return real data with lat/lng
- **`SimulatedMap` widget** (`mobile/lib/shared/widgets/simulated_map.dart`) was NOT deleted — still used by 5 other skeleton screens (`live_navigation_screen.dart`, `day_summary_screen.dart`, `final_completion_screen.dart`, `plan_trip_screen.dart`, `location_details_screen.dart`)
- **T2 vs T3 visual language:** T2 = solid blue (primary), T3 = white + coral (secondary) border. This pattern is used both on the map markers and in the stop list pins. Keep consistent across future screens.
- **Option D (PNG asset markers)** was noted by user for later — design T2/T3 pin SVGs, export at 2x/3x, load with `BitmapDescriptor.fromAssetImage`
- **`flutter analyze`** passes with 6 pre-existing info warnings (all in `location_details_screen.dart`, `location_search_screen.dart`, `trip_service.dart`) — none from our code
