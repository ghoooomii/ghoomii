# Future — On-Demand Destination Population

## Problem

`trip_generate` returns an empty itinerary for any destination that hasn't been manually pre-populated via `region_discover`, `region_populate`, and `hub_connections_populate`. Right now those are curl-only backend utilities — the user has no way to trigger them, and gets no explanation when a trip comes back empty.

## What This Feature Does

When a user picks a destination that has no hub data, automatically trigger population in the background and show a "Mapping this destination..." waiting screen. Trip generation unlocks once population completes (~30-60 seconds).

## Implementation Plan

### Backend

1. New Edge Function `destination_status` — single read-only endpoint:
   - Input: `{ place_id }`
   - Checks `hub_discovery_status` and `hub_population_status` for the place and its children
   - Returns: `{ ready: boolean, status: "unpopulated" | "pending" | "partial" | "populated" }`

2. New Edge Function `destination_prepare` — triggers the full pipeline for a place:
   - Input: `{ place_id }`
   - Calls `region_discover` (if parent is country/state) → `region_populate` for each discovered hub → `hub_connections_populate`
   - Fire-and-forget style: returns immediately with `{ status: "pending" }`
   - Actual work happens async; client polls `destination_status` to track progress

### Flutter

1. In `TripSetupScreen`, after user picks a destination and before showing "Generate Trip":
   - Call `destination_status`
   - If `ready: true` → proceed normally
   - If not ready → call `destination_prepare`, then show a `DestinationPreparationScreen`

2. New `DestinationPreparationScreen`:
   - Shows destination name + "Mapping [Destination]..." with a progress indicator
   - Polls `destination_status` every 5 seconds
   - When `status = populated` → navigate to trip generation
   - Timeout after 3 minutes → show error with retry option

### New Service Method

Add to `trip_service.dart`:
- `checkDestinationStatus({ placeId })` → `GET /functions/v1/destination_status`
- `prepareDestination({ placeId })` → `POST /functions/v1/destination_prepare`

## Notes

- `hub_connections_populate` should be scoped to the destination's country only (not all of India) to keep the wait time reasonable.
- `destination_prepare` should respect existing TTL caches — don't re-populate if already fresh.
- The 5-second polling interval keeps the UX responsive without hammering the backend.
- Pre-populate the top 30-40 Indian destinations before this is built so most users never see the waiting screen.

## When to Do

After auth + trip persistence are in place and the core post-generation screens (`/start-day` onward) are built. Build this when real users start hitting empty trips for destinations you haven't pre-populated.
