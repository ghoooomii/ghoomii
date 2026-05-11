---
name: api-test-skill
description: >
  Test Supabase Edge Functions comprehensively. Use this skill whenever the user wants
  to test, validate, or quality-check a Supabase Edge Function — even if they just say things like
  "check if my function works", "write tests for my edge function", "test my API endpoint",
  "find edge cases in my function", "does my function handle errors correctly", or "run tests on
  this". Triggers on any Supabase edge function testing request, including ad-hoc test runs,
  coverage analysis, regression checks, and test suite generation. Also triggers when the user
  pastes edge function code and asks "is this correct?" or "what could go wrong?".
---

# API Test Skill — Supabase Edge Functions (Ghoomii)

This skill tests Ghoomii's Deno-based Supabase Edge Functions. The primary testing strategy is
**integration tests against the local Supabase stack** — not Vitest unit tests. Ghoomii functions
use `Deno.serve()`, `Deno.env.get()`, and Deno-style imports that don't run in Node without a
significant shim layer. Integration tests against the real local stack catch real bugs (wrong DB
writes, API filtering, cache behaviour) that mocked unit tests miss.

---

## Step 0 — Understand what you're testing

Before writing tests, read the function source. Identify:

- **Route and method**: POST only? GET? OPTIONS for CORS?
- **Auth model**: all Ghoomii functions currently use `verify_jwt = false`
- **Inputs**: required vs optional fields, types, defaults
- **Outputs**: success response shape, each error shape and status code
- **Side effects**: DB tables read/written, external APIs called (Google, OpenAI/Groq)
- **Cache behaviour**: does it check a status table (hub_population_status, hub_discovery_status)?
- **Env vars**: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_PLACES_API_KEY`, `OPENAI_API_KEY`, `GROQ_API_KEY`

---

## Step 1 — Prerequisite: local stack running

All integration tests require:

```powershell
# Terminal 1
supabase start

# Terminal 2
supabase functions serve --env-file .env.local
```

Functions are available at `http://127.0.0.1:54321/functions/v1/<name>`.

If schema changed recently:
```powershell
supabase db reset
supabase gen types typescript --local > types/database.types.ts
```

---

## Step 2 — Integration test suite (primary approach)

Run curl commands for each scenario. Structure tests in this order:

### 2a. Method validation
```powershell
# Must return 405
curl -X GET "http://127.0.0.1:54321/functions/v1/<name>"
curl -X PUT "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{}"
```

### 2b. Input validation
```powershell
# Missing required field → 400
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{}"

# Empty string where value required → 400
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"\"}"

# Malformed JSON → 400 (function must not crash)
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{ bad json"

# Unknown UUID → 404
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"00000000-0000-0000-0000-000000000000\"}"
```

### 2c. Happy path
```powershell
# Seed prerequisite data first if needed (e.g. search_places to get a valid UUID)
curl -X POST "http://127.0.0.1:54321/functions/v1/search_places" -H "Content-Type: application/json" -d "{\"query\":\"Himachal Pradesh\"}"

# Then call the function under test
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"<uuid>\"}"
```

Verify in Studio (`http://127.0.0.1:54323`): check the DB table was written correctly.

### 2d. Cache / TTL behaviour

For functions with cache tables (hub_population_status, hub_discovery_status):

```powershell
# 1. First call — populates cache
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"<uuid>\"}"
# Expect: status = "populated"

# 2. Second call — cache hit, no LLM/Google called
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"<uuid>\"}"
# Expect: status = "cached", same hub list returned

# 3. force_refresh within cooldown window (6hr) — still returns cached
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"<uuid>\",\"force_refresh\":true}"
# Expect: status = "cached" (cooldown active)

# 4. Clear cache manually to test force_refresh bypass
# Run in Studio SQL editor:
# DELETE FROM hub_discovery_status WHERE parent_place_id = '<uuid>';

# 5. After clearing — force_refresh triggers fresh run
curl -X POST "http://127.0.0.1:54321/functions/v1/<name>" -H "Content-Type: application/json" -d "{\"parent_place_id\":\"<uuid>\",\"force_refresh\":true}"
# Expect: status = "populated", fresh data
```

### 2e. Verify DB writes

After happy path, check in Studio or via SQL:

```sql
-- region_discover: cities upserted with correct parent_place_id
SELECT name, node_kind, tier, is_anchor, parent_place_id
FROM places
WHERE parent_place_id = '<uuid>' AND node_kind = 'city';

-- hub_connections_populate: travel times populated (minutes not null)
SELECT origin_hub_id, destination_hub_id, travel_time_minutes, transport_type
FROM hub_connections
LIMIT 10;

-- region_populate: spokes with travel times
SELECT spoke_place_id, tier, travel_time_seconds, distance_km
FROM hub_spokes
WHERE hub_place_id = '<uuid>';
```

---

## Step 3 — LLM-dependent function testing

Functions that call OpenAI/Groq (`region_populate`, `region_discover`):

**With real LLM keys** (preferred locally):
- Ensure `.env.local` has `OPENAI_API_KEY` or `GROQ_API_KEY`
- Serve with `supabase functions serve --env-file .env.local`
- LLM calls are made for real — results vary slightly between runs

**Checking LLM was called vs cached:**
- Watch the function serve terminal: if no LLM log lines appear on second call, cache worked
- Add `console.log("Calling LLM...")` temporarily if needed

**Testing LLM fallback** (OpenAI → Groq):
- Temporarily set `OPENAI_API_KEY=invalid` in `.env.local`
- Re-serve and call the function
- Watch for `"OpenAI failed, falling back to Groq:"` in serve terminal
- Expect: still returns populated result (via Groq)

---

## Step 4 — Google API-dependent function testing

Functions that call Google Places/Distance Matrix:

**Check Text Search filtering:**
- Look for `[Warning] Text Search returned no result for: <name>` in serve terminal
- Expected: admin areas, routes, sublocalities filtered out
- Unexpected: real cities like Shimla/Manali filtered → check `EXCLUDED_*_PRIMARY_TYPES`

**Check Distance Matrix:**
- `hub_connections_populate` uses PostGIS pre-filter then Distance Matrix
- Verify: `travel_time_minutes` is populated (not null) in `hub_connections`
- Verify: both A→B and B→A rows exist for each pair

**Test transit fallback** (for island/ferry destinations):
- Requires a hub near an island — hard to test locally, document as manual test

---

## Step 5 — Vitest unit tests (secondary, for pure logic only)

Only use Vitest for functions/helpers with **no Deno globals and no external calls**. Ghoomii's
shared helpers are candidates:

- `_shared/geo.ts` — `haversineDistance` is pure math, easily testable
- `_shared/llm.ts` — `parseLLMResponse` / `parseLLMHubsResponse` are pure parsers
- `_shared/place_enrichment.ts` — already has Deno tests in `supabase/tests/`

### Setup (only if adding new unit tests)

```powershell
# Check if vitest exists
cat package.json

# Install if missing
npm install --save-dev vitest @types/node
```

Shim Deno globals at the top of any test file that imports Deno-aware code:

```ts
// Must be before any imports that use Deno
(globalThis as any).Deno = {
  env: { get: (k: string) => process.env[k] ?? null },
  serve: () => {},
};
```

### Pure parser unit test example (`_shared/llm.ts`)

```ts
// supabase/functions/_shared/llm.test.ts
import { describe, it, expect } from "vitest";

// Test parseLLMResponse directly (it's not exported — either export it or copy inline)
describe("parseLLMHubsResponse", () => {
  it("parses valid cities array", () => {
    const input = JSON.stringify({
      cities: [
        { name: "Shimla", reason: "Popular hill station" },
        { name: "Manali", reason: "Adventure hub" },
      ],
    });
    // call the parser
    // expect 2 LLMHub objects back
  });

  it("strips markdown code fences", () => {
    const input = "```json\n{\"cities\":[{\"name\":\"Shimla\",\"reason\":\"test\"}]}\n```";
    // expect 1 result
  });

  it("drops entries with missing name", () => {
    const input = JSON.stringify({ cities: [{ reason: "no name here" }] });
    // expect 0 results
  });

  it("throws on invalid JSON", () => {
    expect(() => /* parser */ ("{ bad")).toThrow("LLM returned invalid JSON");
  });
});
```

Run:
```powershell
npx vitest run supabase/functions/_shared/llm.test.ts --reporter=verbose
```

---

## Step 6 — Report results

After running all tests, report in this format:

```
## Test results — <function-name>

### Integration tests
✅ Method validation (GET/PUT → 405)
✅ Missing required field → 400
✅ Unknown UUID → 404
✅ Happy path: status=populated, N results
✅ Cache hit: second call returns cached
✅ DB write verified: rows in <table> with correct fields
❌ force_refresh cooldown: returned 200 instead of cached

### Serve terminal warnings observed
- "Text Search returned no result for: McLeod Ganj" — expected (suburb, not city)

### Issues found
(list each with: what failed, likely cause, suggested fix)

### Coverage gaps
(scenarios that couldn't be tested locally — e.g. transit fallback for islands)
```

---

## Known Ghoomii-specific bugs to probe

- **`parent_place_id` not set on upsert**: discovered cities/places may land with `null` parent — check with SQL after upsert
- **`political` type over-filtering**: Google returns `["locality","political"]` for cities — if `political` is in excluded types, all cities silently drop
- **`onConflict` with no unique constraint**: upsert fails silently with "no unique or exclusion constraint matching" — check migration has the constraint
- **travel_time_minutes vs travel_time_seconds**: `hub_connections` uses minutes, `hub_spokes` uses seconds — never mix them
- **6hr cooldown blocking dev**: `force_refresh=true` within 6hr of last run returns cached — clear the status row manually to bypass
- **LLM truncation**: if `max_tokens` is too low, JSON is cut mid-response → parse failure → 0 results with no error
