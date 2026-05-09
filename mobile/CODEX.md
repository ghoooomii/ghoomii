# Mobile CODEX

## Purpose

This directory contains the Flutter frontend for Ghoomii. It is currently a UI-first travel app prototype with one real backend-integrated flow: location search and place detail lookup through Supabase Edge Functions. Most other screens are present and navigable, but are still powered by static/mock data.

## Stack

- Flutter
- Dart SDK `^3.11.0`
- `go_router` for navigation
- `flutter_riverpod` is installed, but state management is barely used yet
- `http` for calling backend APIs
- `google_fonts` and `flutter_svg` for styling/UI support

See [pubspec.yaml](./pubspec.yaml).

## Directory Layout

- `lib/main.dart`: app entry point, wraps app in `ProviderScope`, boots `MaterialApp.router`
- `lib/core/router/`: route definitions
- `lib/core/theme/`: app colors and theme system
- `lib/core/config/`: frontend API host configuration
- `lib/features/`: screen-by-screen product flows
- `lib/services/`: HTTP client logic for backend access
- `lib/shared/widgets/`: reusable UI widgets like cards, buttons, inputs, simulated map
- `test/`: Flutter tests

## App Flow

The current route map lives in `lib/core/router/app_router.dart`.

Important routes:

- `/`: home screen
- `/location`: location search
- `/plan`: trip planning
- `/itinerary`: trip itinerary
- `/start-day`: start daily route
- `/live-nav`: navigation experience
- `/location-reached`: mark arrival / add memory
- `/day-summary`: daily completion
- `/final-completion`: trip completion
- `/memories`, `/profile`, `/trip-summary`, `/settings`: supporting screens

## What Is Actually Wired

The live backend-connected frontend flow is:

1. Home screen search field opens `LocationSearchScreen`
2. Typing triggers debounced autocomplete calls
3. Selecting a suggestion calls `search_places`
4. The returned place row is shown in `LocationDetailsScreen`

Relevant files:

- `lib/features/home/home_screen.dart`
- `lib/features/location/location_search_screen.dart`
- `lib/features/location/location_details_screen.dart`
- `lib/services/location_service.dart`

## Backend API Integration

Frontend API config is in `lib/core/config/api_config.dart`.

The app assumes Supabase local development ports:

- Edge Functions base URL: `http://<host>:54321/functions/v1`
- Android emulator host: `10.0.2.2`
- iOS/macOS/windows/linux/web host: `127.0.0.1`

Current endpoints referenced by the frontend:

- `GET /autocomplete`
  - Used by `LocationService.autocomplete(query)`
  - Query parameter: `q`
  - Returns a list of suggestions shaped roughly like:
    - `place_id`
    - `name`
    - `secondary_text`

- `POST /search_places`
  - Used by `LocationService.searchPlaces({ placeId, query })`
  - JSON body may contain:
    - `place_id`
    - `query`
  - Returns a list of normalized `places` rows from Supabase

- `place-details`
  - Declared in `ApiConfig`
  - Not implemented in the current backend
  - Do not assume it exists

## Feature Status

Implemented with real backend calls:

- Location autocomplete
- Place lookup by selected Google place id
- Place caching into Supabase through backend
- Place details rendering from backend response

Present but mostly static/mock:

- Home recommendations and recent trips
- Trip planning screen
- Itinerary generation UI
- Start day flow
- Live navigation
- Reached location / memory input
- Day summary
- Final trip completion
- Explore tab placeholder

## Important Frontend Assumptions

- The app is built against a locally running Supabase stack.
- There is no authenticated user flow wired into the Flutter app yet.
- Most trip, route, memory, and progress screens do not persist data.
- `flutter_riverpod` is installed, but there is not yet a clear provider-driven app architecture.
- Navigation is implemented, but many screens currently act like stitched prototype screens rather than production feature modules.

## Known Gaps

- `mobile/test/widget_test.dart` is still the default Flutter counter smoke test and does not match the app.
- The frontend references a `place-details` endpoint that does not exist in `supabase/functions`.
- There is no typed domain model layer yet; backend responses are passed around as `Map`.
- No centralized API client abstraction beyond `LocationService`.
- No auth/session handling is currently visible in the mobile app.

## Agent Guidance

If you are changing this directory:

- Treat `location` search as the only trusted end-to-end backend flow.
- Verify whether a screen is static before assuming it writes to the backend.
- If you add new backend calls, keep `ApiConfig` aligned with actual Edge Functions.
- Prefer promoting repeated `Map` response handling into typed models if you expand the app.
- Check `shared/widgets/` before creating new UI primitives.
- Keep route changes synchronized with `app_router.dart`.

## Useful Commands

Run from `mobile/`:

- `flutter pub get`
- `flutter analyze`
- `flutter test`
- `flutter run`

## Relationship To Supabase

This frontend does not talk directly to Postgres. It talks to Supabase Edge Functions exposed over HTTP. The Edge Functions then call Google Places APIs and Supabase Postgres. For backend behavior, read `../supabase/CODEX.md`.
