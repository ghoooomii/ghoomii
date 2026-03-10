create extension if not exists "pgcrypto";
create extension if not exists "postgis";

create table places (
    id uuid primary key default gen_random_uuid(),

    name text not null,
    description text,

    tier smallint not null check (tier in (1,2,3)),

    parent_place_id uuid references places(id) on delete cascade,

    latitude double precision not null,
    longitude double precision not null,

    city text,
    state text,
    country text,

    rating numeric(3,2),
    popularity_score numeric default 0,

    google_place_id text,

    created_at timestamptz default now(),
    updated_at timestamptz default now()
);

create index idx_places_tier on places(tier);
create index idx_places_parent on places(parent_place_id);
create index idx_places_location on places(latitude, longitude);

create table hub_connections (
    id uuid primary key default gen_random_uuid(),

    origin_hub_id uuid not null references places(id),
    destination_hub_id uuid not null references places(id),

    distance_km numeric,
    travel_time_minutes integer,

    transport_type text,
    scenic_score numeric,

    created_at timestamptz default now()
);

create index idx_hub_origin on hub_connections(origin_hub_id);
create index idx_hub_destination on hub_connections(destination_hub_id);

create table place_connections (
    id uuid primary key default gen_random_uuid(),

    origin_place_id uuid not null references places(id),
    destination_place_id uuid not null references places(id),

    distance_km numeric,
    travel_time_minutes integer,

    path_type text,
    scenic_score numeric,
    difficulty_score numeric,

    created_at timestamptz default now()
);

create index idx_place_conn_origin on place_connections(origin_place_id);
create index idx_place_conn_destination on place_connections(destination_place_id);

create table place_visit_profiles (
    place_id uuid primary key references places(id) on delete cascade,

    average_visit_duration_minutes integer,
    recommended_visit_time text,

    typical_crowd_level text,
    best_season text,

    best_time text,

    indoor_outdoor_type text,
    activity_type text,

    popularity_score numeric,

    created_at timestamptz default now(),
    last_updated timestamptz default now()
);

create table trips (
    id uuid primary key default gen_random_uuid(),

    user_id uuid not null references auth.users(id),

    trip_type text,
    region text,

    start_place_id uuid references places(id),
    end_place_id uuid references places(id),

    total_days integer,

    created_at timestamptz default now(),
    updated_at timestamptz default now()
);

create index idx_trips_user on trips(user_id);

create table trip_stops (
    id uuid primary key default gen_random_uuid(),

    trip_id uuid not null references trips(id) on delete cascade,
    place_id uuid not null references places(id),

    stop_order integer not null,

    planned_day integer,

    estimated_duration_minutes integer
);

create index idx_trip_stops_trip on trip_stops(trip_id);

create table trip_segments (
    id uuid primary key default gen_random_uuid(),

    trip_id uuid not null references trips(id) on delete cascade,

    start_stop_id uuid references trip_stops(id),
    end_stop_id uuid references trip_stops(id),

    segment_order integer,

    estimated_travel_time_minutes integer
);

create table route_options (
    id uuid primary key default gen_random_uuid(),

    trip_segment_id uuid references trip_segments(id) on delete cascade,

    route_name text,

    estimated_duration_minutes integer,
    total_distance_km numeric,

    scenic_score numeric
);

create table route_nodes (
    id uuid primary key default gen_random_uuid(),

    route_option_id uuid references route_options(id) on delete cascade,

    place_id uuid references places(id),

    node_order integer,

    node_tier smallint
);


create table trip_progress (
    id uuid primary key default gen_random_uuid(),

    trip_id uuid references trips(id) on delete cascade,

    current_day integer,

    current_segment_id uuid references trip_segments(id),
    current_stop_id uuid references trip_stops(id),
    current_route_option_id uuid references route_options(id),

    trip_status text,

    last_updated timestamptz default now()
);