# Spec: Trip Planning Flutter Screens

## Overview

Wires the Flutter frontend to the `trip_generate` Edge Function (built in spec 02). The user arrives at `TripSetupScreen` after selecting a place in the existing `LocationSearchScreen`, picks a day count and start location, then generates an itinerary. `ItineraryScreen` shows the result grouped by day with accordion cards, transit-day rows, and a collapsible unscheduled section. From there the user can drill into `PlaceScopeScreen` to add/remove geographic scope or open `AddPlaceScreen` to pin a specific place. Long-pressing a place removes it and regenerates. This is pure Flutter work — no new Edge Functions, no DB changes.

## Depends on

- Spec 02 (`trip_generate` Edge Function) — must be deployed and returning valid itinerary JSON
- `region_children` Edge Function (spec 01) — used by `PlaceScopeScreen` to fetch child nodes
- `autocomplete` + `search_places` Edge Functions (live) — reused in `AddPlaceScreen`
- `mobile/lib/services/location_service.dart` — patterns to follow for `TripService`
- `mobile/lib/core/config/api_config.dart` — needs `tripGenerate` and `regionChildren` endpoints added
- `mobile/lib/core/router/app_router.dart` — existing routes `/plan` and `/itinerary` need live params

## Edge Function Endpoints

No new endpoints. Existing endpoints called by Flutter:

- `POST /functions/v1/trip_generate` — generates itinerary — called by `TripService.generateItinerary()`
- `POST /functions/v1/region_children` — fetches child nodes — called by `TripService.fetchChildren()`
- `GET /functions/v1/autocomplete?q=...` — place autocomplete — reused from `LocationService`
- `POST /functions/v1/search_places` — place lookup + graph link — reused from `LocationService`

## Database Changes

No database changes.

## Flutter Screens & Widgets

**Modify:**

- `mobile/lib/features/plan/plan_trip_screen.dart` — replace static skeleton with live stateful `TripSetupScreen`; receives `PlaceResult` via GoRouter `extra`; day stepper (1–30), autocomplete-backed start/end location fields, "Plan" button that calls `TripService` and navigates to `ItineraryScreen`
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — replace static skeleton with live stateful `ItineraryScreen`; receives `ItineraryScreenArgs` via GoRouter `extra`; accordion per day, transit day rows, unscheduled section, long-press to remove, pull-to-refresh, FAB for `AddPlaceScreen`
- `mobile/lib/core/router/app_router.dart` — update `/plan` and `/itinerary` routes to accept `extra`; add `/place-scope` and `/add-place` routes
- `mobile/lib/core/config/api_config.dart` — add `tripGenerate` and `regionChildren` static getters

**Create:**

- `mobile/lib/features/plan/place_scope_screen.dart` — child node drill-down with checkboxes for include/exclude
- `mobile/lib/features/plan/add_place_screen.dart` — autocomplete search → `search_places` → append to `includeIds`
- `mobile/lib/services/trip_service.dart` — HTTP service for `trip_generate` and `region_children`
- `mobile/lib/models/trip_models.dart` — `TripItinerary`, `ItineraryDay`, `ItineraryPlace`, `UnscheduledPlace`, `PlaceChild`, `ItineraryScreenArgs`, `PlaceScopeArgs`

## Files to Change

- `mobile/lib/features/plan/plan_trip_screen.dart`
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart`
- `mobile/lib/core/router/app_router.dart`
- `mobile/lib/core/config/api_config.dart`

## Files to Create

- `mobile/lib/features/plan/place_scope_screen.dart`
- `mobile/lib/features/plan/add_place_screen.dart`
- `mobile/lib/services/trip_service.dart`
- `mobile/lib/models/trip_models.dart`

## New Dependencies

- Flutter packages: **None** — use existing `http` package and GoRouter
- Deno/npm imports: **None** — backend-only, no changes

## Data Models

```dart
// mobile/lib/models/trip_models.dart

class ItineraryPlace {
  final String id;
  final String name;
  final int tier;           // 2 or 3, from hub_spokes.tier
  final int travelTimeSeconds;
  final double? distanceKm;
}

class ItineraryDay {
  final int day;
  final bool isTransit;
  final String hubId;
  final String hubName;
  final List<ItineraryPlace> places;
}

class UnscheduledPlace {
  final String id;
  final String name;
  final String reason; // "no_capacity" | "excluded" | "unreachable"
}

class TripItinerary {
  final List<ItineraryDay> days;
  final List<UnscheduledPlace> unscheduled;
}

class PlaceChild {
  final String id;
  final String name;
  final String nodeKind;
}

// Screen argument bags passed via GoRouter extra
class ItineraryScreenArgs {
  final String rootPlaceId;
  final String startPlaceId;
  final String rootPlaceName;
  final int days;
  final List<String> includeIds;
  final List<String> excludeIds;
  final TripItinerary itinerary; // pre-loaded result
}

class PlaceScopeArgs {
  final String parentPlaceId;
  final String parentName;
  final String nodeKind;        // "state" | "city"
  final List<String> includeIds;
  final List<String> excludeIds;
}
```

## Service Layer

```dart
// mobile/lib/services/trip_service.dart

class TripService {
  static Future<TripItinerary> generateItinerary({
    required String rootPlaceId,
    required String startPlaceId,
    required int days,
    List<String> includeIds = const [],
    List<String> excludeIds = const [],
  });

  // Calls region_children for PlaceScopeScreen
  static Future<List<PlaceChild>> fetchChildren({
    required String parentPlaceId,
    required String nodeKind, // "state" | "city"
  });
}
```

- Follow static method + typed throw pattern from `location_service.dart`
- Parse JSON into typed `TripItinerary` / `PlaceChild` models
- Throw `Exception` with extracted `error` field on non-200

## Navigation Flow

```
LocationSearchScreen (existing)
  → user taps place result → context.pushNamed('plan', extra: PlaceResult)
  → TripSetupScreen (plan_trip_screen.dart)
      → "Plan" button → TripService.generateItinerary() → context.pushNamed('itinerary', extra: ItineraryScreenArgs)
      → ItineraryScreen (trip_itinerary_screen.dart)
          → tap hub city header → context.pushNamed('place-scope', extra: PlaceScopeArgs)
              → PlaceScopeScreen → "Apply" → regenerate → context.pop()
          → FAB "Add Place" → context.pushNamed('add-place', extra: AddPlaceArgs)
              → AddPlaceScreen → tap result → append id → context.pop(placeId)
          → long-press place → remove from view, add to excludeIds → TripService.generateItinerary() again
          → pull-to-refresh → TripService.generateItinerary() with current state
```

## Rules for Implementation

- Dart only — no platform channels
- All HTTP calls through `TripService` or `LocationService`; never call API from widget
- Follow static method + typed throw pattern of `location_service.dart`
- Use `ApiConfig.baseUrl` — never hardcode host or port
- GoRouter `extra` for screen argument passing; cast with `as ItineraryScreenArgs` in builder
- Existing `/plan` and `/itinerary` route names must stay the same — only update builders
- New routes: `place-scope` at `/place-scope`, `add-place` at `/add-place`
- Loading + error states required on every screen that makes a network call
- `ItineraryScreen` must not re-call `trip_generate` on every rebuild — hold state in `StatefulWidget`; only regenerate on explicit user action
- Transit days: `isTransit=true` → render a "Travel Day" row with hub name and no place list; do not render the accordion expand/collapse for transit days
- Tier badge: T2 = filled circle icon, T3 = outlined circle icon; both use `AppColors.primary`
- Unscheduled section: `ExpansionTile` at bottom of `ItineraryScreen` showing count in header
- `PlaceScopeScreen`: call `region_children` on mount; if response `status == "needs_discovery"` show a message "Cities are being discovered, try again later" and disable Apply
- `AddPlaceScreen`: reuse `LocationService.autocomplete()` for search + `LocationService.searchPlaces()` on tap; return selected place UUID to caller via `context.pop(uuid)`
- Use `AppColors`, `AppSpacing`, `AppRadius`, `AppTheme` tokens throughout — no hardcoded colors or sizes
- `flutter analyze` must pass with zero errors before marking done
- `plan_trip_screen.dart` — start location field defaults to the selected place; user can override via autocomplete (reuse `LocationService.autocomplete()`)
- Day count stepper: min 1, max 30; use the existing `ActionIconButton` widget from `shared/widgets/buttons.dart`

## Definition of Done

- [ ] `TripSetupScreen` renders with selected place name, day stepper (1–30), start location field backed by autocomplete, and "Plan" button
- [ ] Tapping "Plan" calls `trip_generate` (loading spinner shown), navigates to `ItineraryScreen` with response data
- [ ] `ItineraryScreen` shows accordion day cards with hub city header and numbered place list
- [ ] Transit days render as a flat "Travel Day" row with no accordion and no places
- [ ] Long-pressing a place removes it from that day, adds its id to `excludeIds`, and regenerates the itinerary
- [ ] Pull-to-refresh on `ItineraryScreen` regenerates with current include/exclude state
- [ ] `PlaceScopeScreen` fetches and displays children of tapped hub; toggling checkboxes updates include/exclude list; "Apply" triggers regeneration
- [ ] `AddPlaceScreen` shows autocomplete results; tapping a result calls `search_places`, returns place UUID, regenerates itinerary
- [ ] Unscheduled section visible at bottom of `ItineraryScreen` (collapsible, shows count in header)
- [ ] All four screens reachable via named GoRouter routes (`plan`, `itinerary`, `place-scope`, `add-place`)
- [ ] No API calls from widgets — all go through `TripService` or `LocationService`
- [ ] `ApiConfig` has `tripGenerate` and `regionChildren` getters
- [ ] `flutter analyze` passes with zero errors
