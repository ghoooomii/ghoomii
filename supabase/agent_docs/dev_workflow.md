# Dev Workflow

## Typical knowledge graph seeding sequence

```sh
# 1. Search for the parent place to get its UUID
curl -X POST http://127.0.0.1:54321/functions/v1/search_places \
  -H "Content-Type: application/json" -d '{"query":"Himachal Pradesh"}'

# 2. Discover T1 hub cities
curl -X POST http://127.0.0.1:54321/functions/v1/region_discover \
  -H "Content-Type: application/json" -d '{"parent_place_id":"<uuid>"}'

# 3. Populate T2/T3 spokes for each hub
curl -X POST http://127.0.0.1:54321/functions/v1/region_populate \
  -H "Content-Type: application/json" -d '{"hub_place_id":"<city-uuid>"}'

# 4. Populate T1→T1 travel times
curl -X POST http://127.0.0.1:54321/functions/v1/hub_connections_populate \
  -H "Content-Type: application/json" -d '{"country":"India"}'
```

## Bypass 6hr cooldown during dev

```sql
DELETE FROM hub_discovery_status WHERE parent_place_id = '<uuid>';
DELETE FROM hub_population_status WHERE hub_place_id = '<uuid>';
```

## Manually close a place

In Studio SQL editor or Table Editor → `places` → set `is_manually_closed = true`.
The place will appear in `trip_generate` unscheduled with `reason: "closed"` regardless of `travel_month`.

## Test seasonal filtering

```sh
curl -X POST http://127.0.0.1:54321/functions/v1/trip_generate \
  -H "Content-Type: application/json" \
  -d '{"root_place_id":"<uuid>","start_place_id":"<uuid>","days":3,"travel_month":12,"skip_llm_reorder":true}'
```

Check response:
- `unscheduled[].reason = "closed"` → hit `closed_months` or `is_manually_closed`
- `days[].places[].is_off_season = true` → open but not best month
- No flag → normal

## Inspect seasonal data after region_populate

```sql
SELECT name, best_months, closed_months, is_manually_closed
FROM places
WHERE node_kind = 'place' AND city = 'Manali';
```

## Seed test data directly

```sh
docker exec -i supabase_db_<project> psql -U postgres -d postgres < seed.sql
```

## Testing approach

Primary: integration tests via curl against local stack.
Unit tests in `tests/` cover `place_enrichment.ts` helper logic only — not live HTTP behavior.
See `.claude/skills/api-test-skill/SKILL.md` for full test suite patterns.
