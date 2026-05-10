-- KNN helper: given a start place and a set of hub IDs, returns the nearest hub.
-- Used by trip_generate when start_place_id is not itself a T1 hub city.
-- Uses the <-> KNN operator on the places.location geography column (GIST-indexed).
create or replace function nearest_hub_to_place(
  start_place_id uuid,
  hub_ids        uuid[]
)
returns uuid
language sql stable as $$
  select h.id
  from places h, places s
  where h.id = any(hub_ids)
    and s.id = start_place_id
    and h.location is not null
    and s.location is not null
  order by h.location <-> s.location
  limit 1;
$$;
