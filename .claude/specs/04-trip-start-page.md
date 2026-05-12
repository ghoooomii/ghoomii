# Spec: Trip Start Page

## Overview

Wires `StartDayScreen` with real itinerary data and a live Google Map. When the user taps "Let's Go →" on `ItineraryScreen`, Day 1 data (hub name, ordered places with travel time and distance) is passed via GoRouter `extra` and rendered on a `google_maps_flutter` map with numbered pins, a straight-line polyline connecting the stops, and a scrollable stop list below. This is the first live navigation-adjacent screen — it sets up the visual and data contract that `LiveNavigationScreen` will extend later. No new Edge Functions. One backend change: `trip_generate` must include `latitude` and `longitude` on each place in the response so the map can pin them.

## Depends On

- Spec 03 (Trip Planning Flutter) — `ItineraryScreen`, `TripItinerary`, `ItineraryDay`, `ItineraryPlace` all live
- `trip_generate` Edge Function (spec 02) — must be updated to return `latitude` + `longitude` per place
- Google Maps SDK enabled in Google Cloud Console (same project as Places API)
- Google Maps API key available for the mobile app (Android + iOS)

## Edge Function Endpoints

No new endpoints.

**Modified:** `POST /functions/v1/trip_generate`

Response shape changes — each place in `days[].places[]` gains two new fields:

```typescript
interface ItineraryPlace {
  id: string;
  name: string;
  tier: number;
  travel_time_seconds: number;
  distance_km: number | null;
  latitude: number;   // NEW — from places.latitude
  longitude: number;  // NEW — from places.longitude
}

// Hub object also gains coordinates:
interface ItineraryHub {
  id: string;
  name: string;
  latitude: number;   // NEW
  longitude: number;  // NEW
}
```

All other response fields unchanged.

## Database Changes

No schema changes. `places.latitude` and `places.longitude` already exist. The fix is in the `trip_generate` query — it must `SELECT` these columns and include them in the serialised response.

## Flutter Screens & Widgets

**Modify:**

- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — change "Let's Go →" button to pass `StartDayScreenArgs` (Day 1 of `_args.itinerary.days` that is not a transit day, plus `rootPlaceName`) via `context.pushNamed('start-day', extra: ...)`
- `mobile/lib/features/navigation/start_day_screen.dart` — replace hardcoded skeleton with live screen driven by `StartDayScreenArgs`; real `GoogleMap` widget with numbered pins, a straight-line `Polyline` connecting all stops, and a scrollable stop list showing place name, travel time, and distance
- `mobile/lib/models/trip_models.dart` — add `latitude` + `longitude` to `ItineraryPlace`; add `StartDayScreenArgs`
- `mobile/lib/core/router/app_router.dart` — update `/start-day` route builder to cast `state.extra as StartDayScreenArgs`

**No new screens.**

## Files to Change

- `supabase/functions/trip_generate/day_allocator.ts` — include `latitude` + `longitude` when serialising each place
- `mobile/lib/models/trip_models.dart` — add fields + `StartDayScreenArgs`
- `mobile/lib/features/itinerary/trip_itinerary_screen.dart` — pass real args to start-day
- `mobile/lib/features/navigation/start_day_screen.dart` — full rewrite to live data + Google Map
- `mobile/lib/core/router/app_router.dart` — update start-day route builder

## Files to Create

None.

## New Dependencies

Flutter packages to add to `mobile/pubspec.yaml`:

```yaml
google_maps_flutter: ^2.9.0
```

Platform setup required (not in pubspec):

- **Android** — add to `android/app/src/main/AndroidManifest.xml` inside `<application>`:
  ```xml
  <meta-data android:name="com.google.android.geo.API_KEY"
             android:value="YOUR_GOOGLE_MAPS_API_KEY"/>
  ```
- **iOS** — add to `ios/Runner/AppDelegate.swift` before `GeneratedPluginRegistrant`:
  ```swift
  GMSServices.provideAPIKey("YOUR_GOOGLE_MAPS_API_KEY")
  ```
  And add to `ios/Runner/Info.plist`:
  ```xml
  <key>io.flutter.embedded_views_preview</key><true/>
  ```

The Google Maps API key must have **Maps SDK for Android** and **Maps SDK for iOS** enabled in Google Cloud Console (same project as the existing Places API key).

Deno/npm imports: **None**.

## Data Models

```dart
// Add to mobile/lib/models/trip_models.dart

class ItineraryPlace {
  final String id;
  final String name;
  final int tier;
  final int travelTimeSeconds;
  final double? distanceKm;
  final double latitude;   // NEW
  final double longitude;  // NEW
}

class StartDayScreenArgs {
  final ItineraryDay day;        // Day 1 (first non-transit day)
  final String rootPlaceName;    // for AppBar title
}
```

Add to `ItineraryDay`:

```dart
class ItineraryDay {
  // existing fields ...
  final double hubLatitude;   // NEW
  final double hubLongitude;  // NEW
}
```

## Navigation Flow

```
ItineraryScreen
  → "Let's Go →" button
      → find first non-transit day from _args.itinerary.days
      → context.pushNamed('start-day', extra: StartDayScreenArgs(
           day: firstNonTransitDay,
           rootPlaceName: _args.rootPlaceName,
         ))
  → StartDayScreen
      → GoogleMap centred on hub coordinates
      → numbered pins for hub (stop 0) and each place (1..N)
      → Polyline: hub → P1 → P2 → ... → Pn (straight lines, AppColors.primary, width 3)
      → scrollable stop list below the map
      → "Start →" → context.push('/live-nav')  // skeleton, unchanged for now
```

## Rules for Implementation

- TypeScript only for Edge Functions — no JavaScript
- Dart only for Flutter — no platform channels unless strictly necessary
- Use the Supabase client from `_shared/supabase_client.ts`; never instantiate a new one
- Parameterised queries only — no string-interpolated SQL
- Always run `supabase gen types` after any migration
- Tier lives on `hub_spokes.tier`, not `places.tier` — do not write tier to the places entity
- Do not conflate `region_populate` (DB seeding) with trip planning (reading from DB)
- Follow existing `_shared/` helper patterns — extend them rather than duplicating logic
- `search_places` and `region_populate` are the two live backend flows — the `trip_generate` change must not break them
- Edge Functions must handle CORS (`OPTIONS` pre-flight) and return JSON errors with appropriate HTTP status codes
- Flutter HTTP calls go through `TripService`; never call the API directly from a widget
- `StartDayScreen` is a `StatelessWidget` — all data arrives via `StartDayScreenArgs`; no async calls needed
- **Map pins:** hub pin uses `BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)`; place pins use `BitmapDescriptor.defaultMarker` (red); both show the stop number in the `infoWindow`
- **Polyline:** add a single `Polyline` to `GoogleMap.polylines` — `PolylineId('route')`, points = `[hub, ...places]` as `LatLng` list, `color: AppColors.primary`, `width: 3`. No routing API call — straight lines only.
- **Camera:** `CameraPosition` initially centred on hub lat/lng, zoom 11.0; after map is created call `GoogleMapController.animateCamera(CameraUpdate.newLatLngBounds(..., 60.0))` to fit all pins
- Stop list row: numbered circle (matching map pin number), place name (`bodyLarge` bold), then below it travel time formatted as `"X hr Y min"` or `"Y min"` and distance as `"X.X km"` side by side in `labelLarge` muted — both must be shown
- Travel time formatting: `travelTimeSeconds ~/ 3600` hours, `(travelTimeSeconds % 3600) ~/ 60` minutes; if hours == 0 show minutes only
- Hub row: rendered as stop 0 — label "Base: <hubName>", no travel time/distance (it is the starting point)
- "Let's Go →" button in `ItineraryScreen` must not crash if `itinerary.days` is empty or all days are transit — guard and disable the button in that case
- Use `AppColors`, `AppSpacing`, `AppRadius`, `AppTheme` tokens throughout — no hardcoded colors or sizes
- `flutter analyze` must pass with zero errors before marking done
- Remove `SimulatedMap` import and `RouteLinePainter` from `start_day_screen.dart` entirely — do not keep dead code

## Definition of Done

- [ ] `trip_generate` response includes `latitude` and `longitude` on each place and on the hub object
- [ ] `ItineraryPlace.fromJson` parses `latitude` and `longitude` without errors
- [ ] `ItineraryDay.fromJson` parses `hub.latitude` and `hub.longitude`
- [ ] `StartDayScreenArgs` model exists and is imported in router
- [ ] "Let's Go →" in `ItineraryScreen` passes Day 1 `StartDayScreenArgs`; button is disabled if no non-transit day exists
- [ ] `StartDayScreen` renders a live `GoogleMap` centred on the hub with numbered pins for hub + each place
- [ ] A straight-line `Polyline` connects hub → P1 → P2 → ... → Pn in `AppColors.primary` at width 3
- [ ] Stop list shows hub as stop 0 and each place in order with name, formatted travel time, and distance in km
- [ ] Tapping "Start →" navigates to `/live-nav` (existing skeleton)
- [ ] No hardcoded place names, distances, or coordinates remain in `start_day_screen.dart`
- [ ] `SimulatedMap` widget and `RouteLinePainter` removed from `start_day_screen.dart`
- [ ] `flutter analyze` passes with zero errors
- [ ] App runs on Android emulator without crash on the start-day screen
