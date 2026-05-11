# Flow Reference

## Primary app structure

- Entry point is `MaterialApp.router` with `go_router`.
- Root route `/` shows `HomeScreen`.
- `HomeScreen` itself behaves like a shell with local bottom-tab switching for home, explore placeholder, memories, and profile.

## Discovery to trip flow

Use this as the default mental model when wiring new screens or adjusting CTA targets:

1. Home
2. Location search `/location`
3. Location details
4. Plan trip `/plan`
5. Itinerary `/itinerary`
6. Start day `/start-day`
7. Live navigation `/live-nav`
8. Location reached `/location-reached`
9. Day summary `/day-summary`
10. Final completion `/final-completion`
11. Return home with `context.go('/')`

## Flow notes

- Search starts from the home search field or recommended cards.
- `LocationSearchScreen` uses a direct `Navigator.push` into `LocationDetailsScreen`; this is an exception to the broader `go_router` pattern.
- Forward progress screens generally use a bottom CTA anchored in `bottomNavigationBar`.
- Completion screens remove backward friction and emphasize summary, memories, or celebration.
- Profile can lead to settings, and memories can lead to trip summary outside the main trip execution flow.

## Navigation guidance

- Use `context.push` for stepping deeper into the trip flow.
- Use `context.pop` for local back navigation.
- Use `context.go('/')` when the user is finishing a journey and should not back-stack through prior completion screens.
- If touching `LocationDetailsScreen`, consider whether to preserve the current `Navigator.push` exception or migrate it deliberately to router-based navigation. Do not mix both casually.
