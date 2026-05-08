-- Traveler orbit graph: T1 hub → T2/T3 spoke relationships
-- Tier lives on the relationship, not the place entity.
-- A place can be a spoke of multiple hubs (many-to-many).
create table if not exists hub_spokes (
    id uuid primary key default gen_random_uuid(),

    hub_place_id uuid not null references places(id) on delete cascade,
    spoke_place_id uuid not null references places(id) on delete cascade,

    tier smallint not null check (tier in (2, 3)),
    travel_time_seconds integer not null,
    distance_km numeric,
    transport_mode text not null default 'driving'
        check (transport_mode in ('driving', 'transit', 'walking')),

    created_at timestamptz default now(),

    constraint hub_spokes_unique unique (hub_place_id, spoke_place_id, transport_mode)
);

create index if not exists idx_hub_spokes_hub on hub_spokes(hub_place_id);
create index if not exists idx_hub_spokes_hub_tier on hub_spokes(hub_place_id, tier);

-- Tracks agent population state per T1 hub.
-- status='populated' = cache hit, skip agent. status='partial' = ran but found < 5 spokes.
create table if not exists hub_population_status (
    hub_place_id uuid primary key references places(id) on delete cascade,

    status text not null default 'pending'
        check (status in ('pending', 'populated', 'partial', 'failed')),

    spoke_count integer not null default 0,

    search_radius_km numeric not null default 100,
    max_travel_time_s integer not null default 5400,
    transport_mode text not null default 'driving'
        check (transport_mode in ('driving', 'transit', 'walking')),

    confidence numeric check (confidence >= 0 and confidence <= 1),
    error_message text,

    populated_at timestamptz,
    created_at timestamptz default now(),
    updated_at timestamptz default now()
);
