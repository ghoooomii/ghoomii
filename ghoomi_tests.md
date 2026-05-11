# GHOOMI TESTS

---

# TRIP_GENERATION

## 1. Start the backend

### Terminal 1 — from repo root

```bash
supabase start
supabase functions serve --env-file .env.local
```

---

## 2. Run the app

### Terminal 2 — from `mobile/`

```bash
flutter run
```

---

## 3. Flow through the app

- Home → search for a destination (e.g. Manali)
- Set days → Generate Trip
- On the itinerary screen, tap any day card to expand it
- You should see a small 💡 italic line above the places list — that's the tip

### Working result example

```text
Day 1 · Manali ↑

3 places

💡 Head to Solang Valley early while the snow
is firm, then push up to Rohtang Pass...

1. Solang Valley T2 [-]
2. Rohtang Pass T2 [-]
3. Old Manali T3 [-]
```

---

## 4. Troubleshooting

If the tip does not appear, check the functions terminal for:

```text
llm_reorder: failed, returning original order: ...
```

This means the LLM call failed.

Verify:

- `.env.local` contains either:
  - `OPENAI_API_KEY`
  - or `GROQ_API_KEY`
- You passed the env file correctly:

```bash
supabase functions serve --env-file .env.local
```

---

# START PLACE LOGIC

Test support for hotel/current-location starting points.

There are **three layers to test**:

1. DB migration
2. Backend (`curl`)
3. Flutter UI

---

## 1. Apply migrations

```bash
supabase db reset
supabase gen types typescript --local > types/database.types.ts
```

### Verify new Postgres functions exist

Run in Supabase Studio SQL editor (`localhost:54323`):

```sql
select proname
from pg_proc
where proname in (
  'nearest_hub_to_place',
  'nearest_hub_to_coords'
);
```

Expected: **2 rows**

---

## 2. Get test UUIDs from your DB

### Find a T1 hub city

```sql
select id, name
from places
where node_kind = 'city'
limit 5;
```

### Find a spoke / hotel-like place near that hub

```sql
select p.id, p.name, hs.hub_place_id
from places p
join hub_spokes hs
  on hs.spoke_place_id = p.id
limit 5;
```

### Find the root region (country/state)

```sql
select id, name, node_kind
from places
where node_kind in ('country', 'state')
limit 5;
```

---

## 3. Serve functions

```bash
supabase functions serve --env-file .env.local
```

---

# 4. Curl Test Cases

## Case A — Hub as start

Existing behavior — should remain unchanged.

```cmd
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<state-uuid>\",\"start_place_id\":\"<hub-city-uuid>\",\"days\":3,\"skip_llm_reorder\":true}" | jq ".days | length"
```

### Expected

- Returns a valid `days` array
- Day 1 budget unaffected
- No entry fee because start location is already the hub

---

## Case B — Spoke / hotel as start

Tests the new PostGIS nearest-hub resolution path.

```cmd
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<state-uuid>\",\"start_place_id\":\"<spoke-uuid>\",\"days\":3,\"skip_llm_reorder\":true}" | jq ".days[0].hub.name"
```

### Expected

- Resolves to the nearest hub city
- No error returned

---

## Case C — GPS coordinates as start

```cmd
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<state-uuid>\",\"start_latitude\":32.2432,\"start_longitude\":77.1892,\"days\":3,\"skip_llm_reorder\":true}" | jq ".days[0].hub.name"
```

Use coordinates near an actual hub.

Example:

- Manali ≈ `32.24°N, 77.18°E`

### Expected

- Correct nearest hub resolution

---

## Case D — Missing start (should fail)

```cmd
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<state-uuid>\",\"days\":3}" | jq ".error"
```

### Expected

```text
start_place_id or start_latitude + start_longitude is required
```

---

## Case E — Entry fee logic triggers

Use coordinates clearly far from the hub.

Example: Delhi coordinates against Himachal Pradesh root.

```cmd
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<state-uuid>\",\"start_latitude\":28.6139,\"start_longitude\":77.2090,\"days\":3,\"skip_llm_reorder\":true}" | jq ".days[0].places | length"
```

### Expected

- Day 1 contains fewer places
- Entry travel cost consumed part of the budget

---

# 5. Flutter UI Testing

```bash
cd mobile && flutter pub get && flutter run
```

---

## Start location autocomplete

Type values like:

- `Hotel`
- `Cafe`

Expected:

- Returns establishments
- Not limited to cities only

---

## GPS button behavior

### Tap "Use current location"

Expected:

- Permission prompt appears
- Field changes to:
  - `Current location`
- GPS icon becomes active

### Tap again

Expected:

- Clears GPS mode
- Returns to text search mode

---

## Itinerary screen

Generate any trip.

Expand a day card and scroll to the bottom of the places list.

Expected row:

```text
🛏 Return to [hub name]
End of Day · Rest & Recharge
```

Uses:

- `Icons.bed_outlined`

```

```
