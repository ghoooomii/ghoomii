# 03 — Trip Planning Flutter Screens

## What This Feature Does

Builds the Flutter UI for trip planning: a day selector, itinerary view grouped by day, scope drill-down for adding countries/states/cities, and a place-search screen for appending individual places. Calls the `trip_generate` Edge Function (built in `01_trip_generate_edge_function.md`).

**Prerequisite:** `01_trip_generate_edge_function.md` must be complete and returning valid itinerary JSON.

---

## Screen Reference

Design reference: `stitch/plan_trip_page/screen.png` (image) and `stitch/plan_trip_page/code.html` (HTML mockup).

Two skeleton files already exist:
- `mobile/lib/features/plan/planTripScreen`
- `mobile/lib/features/plan/itinerary`

Review both before creating new files — reuse or modify rather than replace if the structure fits.

---

## Screens to Build

### `TripSetupScreen`

Entry point. User arrives here after selecting a place from `LocationSearchScreen`.

- Displays selected place name and node_kind badge (country / state / city)
- Day count slider: 1–30 days
- Start location field (defaults to selected place, editable via `autocomplete`)
- End location field (optional, same autocomplete)
- "Generate Itinerary" button → calls `trip_service.generateItinerary()` → navigates to `ItineraryScreen`
- Loading state while generation is in progress

### `ItineraryScreen`

Displays the generated itinerary from `trip_generate`.

- List grouped by day: day header showing hub city name + day number
- Each day lists its places with tier badge, travel time, distance
- Transit days shown as a distinct "Travel Day" row (no places)
- Unscheduled places shown in a collapsible section at the bottom
- Tap a hub city → `PlaceScopeScreen` (add/remove cities)
- "Add Place" FAB → `AddPlaceScreen`
- Long-press a place → remove it (calls `trip_generate` again with updated `exclude_place_ids`)
- Pull-to-refresh regenerates itinerary with current include/exclude state

### `PlaceScopeScreen`

Drill-down for adding or removing geographic scope.

- Shows children of the tapped node (states under a country, cities under a state)
- Each child has a checkbox — checked = included in itinerary scope
- Toggling a country/state/city adds or removes its sub-tree from `include_place_ids` / `exclude_place_ids`
- "Apply" button → triggers itinerary regeneration
- Calls `region_children` Edge Function to fetch children lazily

### `AddPlaceScreen`

Lets the user search for and append a specific place.

- Search bar backed by `autocomplete` Edge Function
- Result tapped → calls `search_places` → appends returned place uuid to `include_place_ids`
- Navigates back to `ItineraryScreen` and regenerates

---

## Navigation Flow

```
LocationSearchScreen (existing)
  → user selects a place (country / state / city)
  → TripSetupScreen
      → "Generate" → trip_service.generateItinerary(...)
      → ItineraryScreen
          → tap hub city → PlaceScopeScreen → apply → regenerate
          → tap "Add Place" FAB → AddPlaceScreen → search → append → regenerate
          → long-press place → remove → regenerate
```

---

## Service Layer

**New file:** `mobile/lib/services/trip_service.dart`

```dart
Future<TripItinerary> generateItinerary({
  required String rootPlaceId,
  required String startPlaceId,
  required int days,
  List<String> includeIds = const [],
  List<String> excludeIds = const [],
});
```

- POSTs to `/functions/v1/trip_generate`
- Parses response into typed Dart models
- Throws typed exceptions on HTTP errors

**Dart models to create:** `TripItinerary`, `ItineraryDay`, `ItineraryPlace` (under `mobile/lib/models/` or `mobile/lib/features/plan/models/`).

---

## Files to Create

- `mobile/lib/features/plan/trip_setup_screen.dart`
- `mobile/lib/features/plan/itinerary_screen.dart`
- `mobile/lib/features/plan/place_scope_screen.dart`
- `mobile/lib/features/plan/add_place_screen.dart`
- `mobile/lib/services/trip_service.dart`
- `mobile/lib/models/trip_itinerary.dart` (or equivalent model path)

## Files to Change

- `mobile/lib/core/router/app_router.dart` — add routes for the four new screens
- `mobile/lib/features/plan/planTripScreen` — review; replace or extend as needed
- `mobile/lib/features/plan/itinerary` — review; replace or extend as needed

---

## New Dependencies

- Flutter packages: none expected — use existing HTTP client pattern from `location_service.dart`
- If a day-count slider or custom UI component is needed, check existing packages in `pubspec.yaml` before adding new ones

---

## Rules for Implementation

- Dart only for Flutter — no platform channels
- HTTP calls go through `trip_service.dart`; never call the API directly from a widget
- Follow existing service pattern in `mobile/lib/services/location_service.dart`
- All four screens must be reachable from `app_router.dart`
- Loading and error states required on every screen that makes a network call
- Use the design reference at `stitch/plan_trip_page/` — match layout and component style
- Do not duplicate autocomplete or search logic — reuse patterns from `LocationSearchScreen` for `AddPlaceScreen`

---

## Definition of Done

- [ ] `TripSetupScreen` renders with selected place name, day slider (1–30), start location field, and "Generate" button
- [ ] Tapping "Generate" calls `trip_generate` and navigates to `ItineraryScreen` with response data
- [ ] `ItineraryScreen` shows places grouped by day with hub city headers and tier badges
- [ ] Transit days render as a distinct "Travel Day" row with no places listed
- [ ] Long-pressing a place removes it and regenerates the itinerary
- [ ] `PlaceScopeScreen` shows children of a tapped hub and toggling a checkbox updates include/exclude list
- [ ] `AddPlaceScreen` autocomplete search returns results and appending a place triggers regeneration
- [ ] All four screens are reachable via `app_router.dart`
- [ ] No API calls made directly from widgets — all go through `trip_service.dart`
- [ ] `flutter analyze` passes with no errors
