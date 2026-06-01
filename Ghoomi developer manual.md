## Seed the DB with a destination first. The flow is:

**1. Step 1** — Add a T1 hub city (e.g. Manali)
curl.exe -s -X POST http://127.0.0.1:54321/functions/v1/search_places -H "Content-Type: application/json" -d '{\"query\":\"Manali\"}'

This stores the place and returns its id. Copy it.

**2. Step 2** — Populate spokes for that hub
curl -s -X POST http://127.0.0.1:54321/functions/v1/region_populate -H "Content-Type: application/json" -d "{\"hub_place_id\":\"<id-from-	step-1>\"}"

This calls LLM + Google to discover T2/T3 places around Manali and stores them in hub_spokes. Takes ~30-60 seconds.

**3. Step 3** — Now test trip generation
curl -s -X POST http://127.0.0.1:54321/functions/v1/trip_generate -H "Content-Type: application/json" -d "{\"root_place_id\":\"<id-from-step-1>\",\"start_place_id\":\"<id-from-step-1>\",\"days\":3}' | jq .
