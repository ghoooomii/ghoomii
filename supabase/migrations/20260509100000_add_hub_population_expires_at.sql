alter table hub_population_status
add column if not exists expires_at timestamptz;

-- Backfill: existing populated/partial rows expire in 90 days
update hub_population_status
set expires_at = now() + interval '90 days'
where status in ('populated', 'partial')
  and expires_at is null;

create index if not exists idx_hub_population_expires
on hub_population_status(hub_place_id, expires_at)
where status in ('populated', 'partial');
