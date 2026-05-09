# 01 — Trip Planning & Itinerary Generation

## What This Feature Does

User selects a geographic scope (country, state, or city), sets the number of days, and the system generates a full itinerary. The user can then add/remove countries, states, cities, or individual places before the itinerary is finalized.

**Prerequisite:** `02_knowledge_graph_population.md` must be complete before this can be built — `trip_generate` depends on `region_discover`, `region_children`, and `hub_connections` being populated.

---

## Entry Points (what the user can select to start a trip)

| Selection | Example | Behaviour |
|---|---|---|
| Country | Australia | Discover states → T1 cities per state → spokes per city |
| State | Western Australia | Discover T1 cities → spokes per city |
| City | Sydney | Spokes directly via `region_populate` |

All three entry points flow through `search_places` and land as a `places` row with the correct `node_kind`.

---

## Backend — What Needs to Be Built

### `trip_generate` (new Edge Function)

**Purpose:** Given a root scope + number of days, return a structured itinerary.

Input:
```json
{
  "root_place_id": "<uuid>",
  "start_place_id": "<uuid>",
  "days": 7,
  "include_place_ids": ["<uuid>", ...],
  "exclude_place_ids": ["<uuid>", ...]
}
```

Behaviour:
1. Walk scope tree: country → states → T1 cities → T2/T3 spokes (from `hub_spokes`)
2. For any T1 city with no spokes yet: call `region_populate` inline
3. Score and select spokes: prioritize T2 first, fill with T3
4. Sequence hub cities: nearest-neighbor from `start_place_id` using `hub_connections` travel times
5. Allocate days per hub: cumulative `travel_time_seconds`, 8hr day budget
6. Inject transit days: inter-hub travel > 4hr → insert transit day
7. Order places within each day: direction clustering (quadrants) + nearest-neighbor within cluster
8. Apply user overrides: force-include or force-exclude specific places

Output:
```json
{
  "days": [
    {
      "day": 1,
      "hub": { "id", "name" },
      "places": [{ "id", "name", "tier", "travel_time_seconds", "distance_km" }]
    }
  ],
  "unscheduled": [{ "id", "name", "reason": "no_capacity" }]
}
```

---

## Auto-Plan Routing: How Places Are Ordered

### Macro: Hub City Sequencing (city-to-city order)

**Algorithm: Greedy Nearest Neighbor from start point**

```
Start: Sydney (provided by user)
Hubs: Sydney, Gold Coast, Cairns

Step 1: Sydney → nearest unvisited → Gold Coast
Step 2: Gold Coast → nearest unvisited → Cairns
Step 3: Cairns → end point (if specified)
```

Greedy TSP approximation — good enough for 5–15 cities. Needs `hub_connections` populated (see `02_knowledge_graph_population.md`).

**Transit day injection**: inter-hub travel > 4hr → insert transit day with no spokes.

### Micro: Place Ordering Within a Day

1. Compute bearing from hub to each spoke
2. Group into compass quadrants (N / E / S / W)
3. One quadrant cluster per day — no zigzagging
4. Within cluster: nearest-neighbor from hub → next → next → return

```
Day 1 Manali (N): Solang Valley → Rohtang Pass → back
Day 2 Manali (S): Naggar → back
```

### Day Budget

- Default: **28800s (8hr)**
- Spokes added until budget exhausted → overflow rolls to next day → excess goes to `unscheduled`

### Multi-Hub Day Edge Case

Small countries / dense regions: define one base hub per day. Mix two hubs on same day only if both under 30min from each other.

### Components Needed Inside `trip_generate`

| Component | Input | Output |
|---|---|---|
| Hub sequencer | hub list + start point + `hub_connections` | ordered hub list |
| Day allocator | ordered hubs + spoke travel times | hub → day assignments |
| Direction clusterer | hub coords + spoke coords | spoke → quadrant |
| Nearest-neighbor sorter | hub + spoke list for a day | ordered place list |
| Transit day injector | inter-hub travel time | extra day inserted |

---

## Flutter — What Needs to Be Built

### Screens

| Screen | Purpose |
|---|---|
| `TripSetupScreen` | Selected place + day slider (1–30). "Generate Itinerary" button. |
| `ItineraryScreen` | Generated itinerary grouped by day. Hub + places per day. |
| `PlaceScopeScreen` | Drill-down: country → states → cities. Check/uncheck. |
| `AddPlaceScreen` | `autocomplete` + `search_places`. Adds place to itinerary. |

### Flow

```
LocationSearchScreen (existing)
  → user selects Australia
  → TripSetupScreen (days slider)
  → "Generate" → calls trip_generate
  → ItineraryScreen
      → tap state/city → PlaceScopeScreen (add/remove)
      → tap "Add Place" → AddPlaceScreen → search_places → appended
      → long-press place → remove
```

### Service

`mobile/lib/services/trip_service.dart`:
- `generateItinerary(rootPlaceId, startPlaceId, days, includeIds, excludeIds)`

---

## Build Order

1. `trip_generate` Edge Function (all routing components)
2. Flutter: `TripSetupScreen` + `ItineraryScreen`
3. Flutter: `PlaceScopeScreen`
4. Flutter: `AddPlaceScreen`

---

## What Is Already Done

- `search_places` — stores country/state/city/place nodes correctly
- `region_populate` — T2/T3 spoke discovery per T1 city
- `hub_spokes` — travel times, distance, transport mode
- `autocomplete` — place name suggestions
- `linkSpokeToNearestHub` — auto-links user-searched places

## Dependencies (must exist before building)

- `region_discover` → T1 cities seeded per state/country
- `region_children` → drill-down data available
- `hub_connections` → inter-hub travel times for macro routing
- All three in `02_knowledge_graph_population.md`
