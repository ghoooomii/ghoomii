-- Add geospatial column
alter table places
add column if not exists location geography(Point,4326);

-- Populate from latitude / longitude
update places
set location = ST_SetSRID(ST_MakePoint(longitude, latitude),4326)::geography
where location is null;

-- Ensure column exists
alter table places
alter column location set not null;

-- Create spatial index
create index idx_places_geo
on places using GIST(location);