# API And State Reference

## Current integration pattern

- Screens currently orchestrate user interaction directly.
- Network calls live in `mobile/lib/services/`.
- `LocationService` is the main example of backend integration.
- Endpoint constants also exist in `mobile/lib/core/config/api_config.dart`, but the service currently hardcodes `baseUrl`; keep new work more centralized than the current inconsistency.

## Existing service behavior

### `LocationService.autocomplete`

- Uses `GET`
- Endpoint shape: `/functions/v1/autocomplete?q=<query>`
- Returns a decoded JSON list
- Used from the location search screen with a 300ms debounce

### `LocationService.searchPlaces`

- Uses `POST`
- Endpoint shape: `/functions/v1/search_places`
- Sends JSON body `{ "query": query }`
- Returns a decoded JSON list

## Recommended pattern for new API work

1. Add or update endpoint constants in `mobile/lib/core/config/api_config.dart`.
2. Add a service method in `mobile/lib/services/` for the request.
3. Encode request bodies with `jsonEncode`.
4. Check status codes and throw a focused exception on failure.
5. Decode response JSON in the service and return structured data that the screen can render.
6. Keep debouncing, optimistic UI, and navigation decisions in the screen layer unless multiple screens need the same logic.

## Screen responsibilities

- Collect user input
- Trigger service calls
- Handle loading, empty, and error states
- Avoid updating UI after async work when the widget is unmounted
- Navigate after a meaningful result is available

## Consistency guardrails

- Prefer `ApiConfig` over duplicating endpoint strings.
- Keep one service responsible for one backend area.
- Do not call `http` directly from a screen when a service abstraction is reasonable.
- If introducing Riverpod state, do it for shared or long-lived state, not just to wrap one short request flow.
