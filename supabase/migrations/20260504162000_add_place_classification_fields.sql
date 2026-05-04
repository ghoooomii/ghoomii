alter table public.places
add column if not exists place_class text,
add column if not exists primary_type text,
add column if not exists user_ratings_total integer;

update public.places
set place_class = case
    when node_kind = 'city' then 'city_anchor'
    when node_kind in ('country', 'state') then 'admin_area'
    else 'secondary_attraction'
  end
where place_class is null;

alter table public.places
alter column place_class set default 'secondary_attraction',
alter column place_class set not null;

alter table public.places
drop constraint if exists places_place_class_check;

alter table public.places
add constraint places_place_class_check
check (
  place_class in (
    'admin_area',
    'city_anchor',
    'major_attraction',
    'secondary_attraction',
    'experience_area',
    'amenity',
    'transport_utility'
  )
);

create index if not exists idx_places_place_class on public.places(place_class);
