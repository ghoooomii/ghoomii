# CLAUDE.md — Mobile (Flutter)

Flutter frontend for Ghoomii. Dart SDK ^3.11.0.

## Commands

```sh
flutter pub get          # install dependencies
flutter run              # run on connected device/emulator
flutter analyze          # lint
flutter test             # tests (currently only default smoke test)
```

## Stack

- **Routing:** GoRouter (`lib/core/router/app_router.dart`)
- **State:** Riverpod — wrap stateful widgets with `ConsumerWidget` / `ConsumerStatefulWidget`
- **HTTP:** `http` package — calls go through service files in `lib/services/`, never from widgets
- **Theme:** `lib/core/theme/app_theme.dart` — use theme tokens, never hardcode colors
- **Maps:** `google_maps_flutter` — API key in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/AppDelegate.swift`; Maps SDK for Android + iOS must be enabled in Google Cloud Console

## Structure

```
lib/
  core/
    config/     # api_config.dart — backend host constants
    router/     # app_router.dart — all GoRouter routes
    theme/      # app_theme.dart
    utils/
  features/     # one folder per screen group
  services/     # HTTP service layer
  shared/
    widgets/    # reusable widgets
  main.dart
```

## Routes

All routes live in `lib/core/router/app_router.dart`. Navigate via named routes:
`context.goNamed('plan')` not string literals.

| Route               | Screen                | Status   |
| ------------------- | --------------------- | -------- |
| `/`                 | HomeScreen            | live     |
| `/location`         | LocationSearchScreen  | live     |
| `/plan`             | TripSetupScreen       | live     |
| `/itinerary`        | ItineraryScreen       | live     |
| `/place-scope`      | PlaceScopeScreen      | live     |
| `/add-place`        | AddPlaceScreen        | live     |
| `/start-day`        | StartDayScreen        | live     |
| `/live-nav`         | LiveNavigationScreen  | live     |
| `/location-reached` | LocationReachedScreen | live     |
| `/day-summary`      | DaySummaryScreen      | live     |
| `/final-completion` | FinalCompletionScreen | skeleton |
| `/memories`         | MemoriesScreen        | skeleton |
| `/profile`          | ProfileScreen         | skeleton |
| `/trip-summary`     | TripSummaryScreen     | skeleton |
| `/settings`         | SettingsScreen        | skeleton |

## Active Backend Flows

`lib/services/location_service.dart`:
- `autocomplete(query)` → `GET /functions/v1/autocomplete`
- `searchPlaces({placeId, query})` → `POST /functions/v1/search_places`

`lib/services/trip_service.dart`:
- `generateItinerary(...)` → `POST /functions/v1/trip_generate`
- `fetchChildren({parentPlaceId, nodeKind})` → `POST /functions/v1/region_children`

`/start-day` and later screens are UI skeletons with no live data.

## Gotchas

- **Android emulator localhost:** `api_config.dart` resolves to `10.0.2.2` on Android and `127.0.0.1` on everything else. Never hardcode the host.
- **`api_config.dart`'s `placeDetails` getter** has no matching Edge Function — calling it returns 404.
- **Nav args chain:** `StartDayScreenArgs` → `LiveNavScreenArgs` → `DaySummaryArgs` all carry `allDays: List<ItineraryDay>` + `dayIndex` + `rootPlaceName` so `DaySummaryScreen` can launch the next day's `StartDayScreen` without going back to the itinerary.
- **GoRouter `extra` for typed args:** complex screens receive an `*Args` object via `s.extra`. Cast explicitly in the route builder: `s.extra as ItineraryScreenArgs`. Never use query params for multi-field screen state.
- **Navigation return values:** `context.pushNamed()` returns `null` on back. Guard regeneration calls with `if (result is ExpectedType && mounted)` — do not regenerate on null.
- **Tests are stubs** — `test/widget_test.dart` is the default Flutter counter test. Do not rely on it to verify feature correctness.
- **New services** follow the pattern in `location_service.dart`: static methods, typed throws, JSON decode helpers.
- **Google Maps hot reload:** map tile/overlay changes (markers, polylines) do not reflect on hot reload — always full restart (`R`) for map changes.
- **Custom map markers:** use `dart:ui` `PictureRecorder` + `BitmapDescriptor.bytes()` (not the deprecated `fromBytes()`). Marker building is async — initialize in `initState`, store in state, call `setState` when done.
- **`CustomButton.onPressed`** accepts `VoidCallback?` — passing `null` disables the button via `ElevatedButton`'s built-in disabled state.

## Flutter Code Review

Whenever I ask you to review, audit, or check Flutter/Dart code,
load and apply `.claude/skills/flutter-review.md` as your checklist.

## Automated Verification

- After writing or modifying any test file, always run `flutter test <file_path>` and fix failures before finishing.
- After modifying lib/ code, run `flutter test` to check for regressions.
- Never consider a task done if `flutter test` is failing.
- For integration tests, run `flutter test integration_test/<file>` with a connected device.
