# Future: End Location Support in Trip Generation

## Problem

The current trip generation flow only accepts a **start location**. The itinerary is built outward from there using greedy nearest-neighbor hub sequencing and compass-quadrant day allocation. There is no concept of where the user's trip ends.

This causes two real issues:

**1. The last day is arbitrary**
The final day of the trip is whichever compass quadrant happens to be scheduled last. It may point in completely the wrong direction relative to where the user needs to be (e.g., airport, train station, next destination).

**2. No exit-biased routing**
A user flying out of Shimla should spend their last day in places that are on the way to Shimla, not on the opposite side of their hub. The current system has no way to express this.

---

## Concrete Example

User trip: 7 days in Himachal Pradesh  
Start: Hotel in Manali  
End: Shimla airport (flight out)

Current behavior: Day 7 might be scheduled in the North quadrant of Manali (toward Rohtang), requiring a long backtrack to Shimla on departure day.

Desired behavior: Day 6–7 should route toward Shimla, ideally visiting places between Manali and Shimla on the penultimate and final days.

---

## What Needs to Change

### Backend

**`trip_generate/index.ts`**
- Accept optional `end_place_id` or `end_latitude + end_longitude` (mirrors start location input)
- Same resolution logic as start: if non-hub, PostGIS `nearest_hub_to_place` / `nearest_hub_to_coords` to find the nearest hub

**`trip_generate/hub_sequencer.ts`**
- Current: greedy NN walk starting from `resolvedStartId`, no end constraint
- New: greedy NN walk that also biases toward `resolvedEndId` on the final hop — the last hub in the sequence should be the one closest to the end location
- Simple implementation: after the greedy walk completes, swap the last hub if the end hub isn't already last

**`trip_generate/day_allocator.ts`**
- Last day (final hub): use `endLocation` as the NN origin for spoke ordering instead of hub center, so places visited on the last day are on the way out
- Mirror of the existing `startLocation` → `nnOrigin` logic for Day 1

**`trip_generate/index.ts` (body type)**
```ts
type TripGenerateBody = {
  ...
  end_place_id?: string;
  end_latitude?: number;
  end_longitude?: number;
};
```

### Flutter

**`models/trip_models.dart` — `ItineraryScreenArgs`**
- Add `endPlaceId?: String`, `endLatitude?: double`, `endLongitude?: double`

**`services/trip_service.dart`**
- Pass end location fields in the request body

**`features/plan/plan_trip_screen.dart`**
- Add an "End Location" field below Start Location
- Same UX pattern: autocomplete (using `autocompleteStart` / `mode=start`) + "Use current location" option
- Default: empty (trip ends wherever — current behavior)

**`features/itinerary/trip_itinerary_screen.dart`**
- "Return to Base" row on the last day should say "Head to [end location name]" instead of "Return to [hub name]" when an end location is set

---

## Data Model Impact

No schema changes needed. The end location uses the same `places` table and existing PostGIS functions (`nearest_hub_to_place`, `nearest_hub_to_coords`).

---

## Edge Cases to Handle

| Case | Behavior |
|---|---|
| End location same as start | Round trip — sequencer should try to end at the start hub |
| End location not reachable via hub_connections | Fall back to last hub in greedy sequence |
| Single-hub trip with end location | Day allocator uses endLocation as NN origin on last day |
| End location provided without start | Valid — resolve to nearest hub, no Day 1 entry fee |

---

## Why Deferred

- No schema changes required, so this won't block other migrations
- The hook points (sequencer end-anchor, allocator last-day origin) are clean and isolated
- Validates core trip generation UX first before adding exit-routing complexity
