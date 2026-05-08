alter table public.places
add column if not exists is_anchor boolean not null default false,
add column if not exists anchor_source text;

update public.places
set
  is_anchor = true,
  anchor_source = coalesce(anchor_source, 'derived')
where node_kind = 'city'
  and place_class = 'city_anchor'
  and is_anchor = false;

alter table public.places
drop constraint if exists places_anchor_source_check;

alter table public.places
add constraint places_anchor_source_check
check (
  anchor_source is null or anchor_source in ('derived', 'manual')
);

create index if not exists idx_places_anchor_lookup
on public.places (is_anchor, state, country, name);
