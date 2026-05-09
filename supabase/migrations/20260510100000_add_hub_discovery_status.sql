-- Hub discovery status: tracks LLM-based T1 city discovery runs per country/state node.
-- Mirrors hub_population_status pattern.
create table if not exists hub_discovery_status (
  id              uuid primary key default gen_random_uuid(),
  parent_place_id uuid not null unique references places(id) on delete cascade,
  status          text not null default 'pending'
                    check (status in ('pending', 'populated', 'partial', 'failed')),
  hub_count       integer not null default 0,
  error_message   text,
  populated_at    timestamptz,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now(),
  expires_at      timestamptz
);

create index if not exists idx_hub_discovery_expires
  on hub_discovery_status(parent_place_id, expires_at)
  where status in ('populated', 'partial');

-- Unique constraint on hub_connections (missing from initial schema)
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'hub_connections_unique'
  ) then
    alter table hub_connections
      add constraint hub_connections_unique
      unique (origin_hub_id, destination_hub_id, transport_type);
  end if;
end $$;

-- PostGIS helper: returns T1 hub pairs within a straight-line distance threshold.
-- Used by hub_connections_populate to pre-filter before calling Distance Matrix.
create or replace function get_hub_pairs_within_distance(
  max_distance_km numeric,
  country_filter  text default null
)
returns table (
  origin_id      uuid,
  destination_id uuid,
  distance_km    numeric
)
language sql stable as $$
  select
    a.id as origin_id,
    b.id as destination_id,
    (ST_Distance(a.location, b.location) / 1000)::numeric as distance_km
  from places a
  cross join places b
  where a.id <> b.id
    and a.node_kind = 'city' and b.node_kind = 'city'
    and a.is_anchor = true  and b.is_anchor = true
    and a.location is not null and b.location is not null
    and (country_filter is null or (a.country = country_filter and b.country = country_filter))
    and ST_Distance(a.location, b.location) / 1000 < max_distance_km;
$$;
