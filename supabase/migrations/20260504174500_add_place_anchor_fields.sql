alter table public.places
add column if not exists locality_name text,
add column if not exists anchor_city_name text;

update public.places
set anchor_city_name = city
where anchor_city_name is null and city is not null;
