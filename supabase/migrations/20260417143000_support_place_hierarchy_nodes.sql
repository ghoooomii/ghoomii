alter table public.places
add column if not exists node_kind text;

update public.places
set node_kind = 'place'
where node_kind is null;

alter table public.places
alter column node_kind set default 'place',
alter column node_kind set not null,
alter column latitude drop not null,
alter column longitude drop not null,
alter column location drop not null;

alter table public.places
drop constraint if exists places_node_kind_check;

alter table public.places
add constraint places_node_kind_check
check (node_kind in ('country', 'state', 'city', 'place'));

alter table public.places
drop constraint if exists places_country_parent_check;

alter table public.places
add constraint places_country_parent_check
check (node_kind <> 'country' or parent_place_id is null);

create unique index if not exists idx_places_country_name_unique
on public.places (lower(name))
where node_kind = 'country';

create unique index if not exists idx_places_admin_name_parent_unique
on public.places (node_kind, lower(name), parent_place_id)
where node_kind in ('state', 'city');
