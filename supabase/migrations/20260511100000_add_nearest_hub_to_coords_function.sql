-- KNN helper: given raw GPS coordinates and a set of hub IDs, returns the nearest hub.
-- Used by trip_generate when start_latitude + start_longitude are provided instead of a place_id.
-- Uses the <-> KNN operator on the places.location geography column (GIST-indexed).
-- Note: ST_MakePoint takes (longitude, latitude) — not (lat, lon).
create or replace function nearest_hub_to_coords(
  start_lat  float8,
  start_lon  float8,
  hub_ids    uuid[]
)
returns uuid
language sql stable as $$
  select h.id
  from places h
  where h.id = any(hub_ids)
    and h.location is not null
  order by h.location <-> ST_SetSRID(ST_MakePoint(start_lon, start_lat), 4326)::geography
  limit 1;
$$;
