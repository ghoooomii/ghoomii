-- user_profiles: one row per auth user, created by trigger on signup
create table user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  age integer,
  home_city text,
  home_city_place_id uuid references places(id) on delete set null,
  travel_style text check (travel_style in (
    'adventure', 'relaxed', 'cultural', 'foodie', 'nature', 'spiritual'
  )),
  travel_persona text check (travel_persona in (
    'solo', 'couple', 'family', 'group'
  )),
  preferences jsonb,
  onboarding_complete boolean not null default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- auto-create profile row on new auth signup
create or replace function handle_new_user()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  insert into user_profiles (id, display_name)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data->>'display_name',
      split_part(new.email, '@', 1)
    )
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- trips: add missing columns (total_days already exists — not added here)
alter table trips
  add column status text not null default 'draft'
    check (status in ('draft', 'upcoming', 'active', 'completed')),
  add column title text,
  add column root_place_id uuid references places(id) on delete set null,
  add column start_date date,
  add column end_date date,
  add column itinerary_json jsonb,
  add column visibility text not null default 'private'
    check (visibility in ('private', 'public'));

-- RLS: user_profiles
alter table user_profiles enable row level security;

create policy "users can read own profile"
  on user_profiles for select using (auth.uid() = id);

create policy "users can update own profile"
  on user_profiles for update using (auth.uid() = id);

-- RLS: trips
alter table trips enable row level security;

create policy "users can read own trips"
  on trips for select using (auth.uid() = user_id);

create policy "users can insert own trips"
  on trips for insert with check (auth.uid() = user_id);

create policy "users can update own trips"
  on trips for update using (auth.uid() = user_id);

create policy "users can delete own trips"
  on trips for delete using (auth.uid() = user_id);
