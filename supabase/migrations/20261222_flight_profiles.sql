-- Flight module: per-user traveller profile + preferences.
-- One row per signed-in user; the flight app's Profile tab reads and writes it
-- so an edited name, home airport, travel preference or notification toggle
-- survives an app restart and follows the account across devices.

create table if not exists public.flight_profiles (
  user_id          uuid primary key references auth.users(id) on delete cascade,
  first_name       text,
  last_name        text,
  email            text,
  phone            text,
  avatar_url       text,
  home_airport     jsonb,              -- {code,name,fullName,city,country}
  seat_preference  text,              -- SeatPreference.name
  meal_preference  text,              -- MealPreference.name
  cabin_class      text,              -- CabinClass.name
  currency         text,
  language         text,
  notifications    jsonb,              -- {flightUpdates:true, checkIn:true, ...}
  updated_at       timestamptz not null default now()
);

alter table public.flight_profiles enable row level security;

-- Own-row only. A user may read, create and update exactly their own profile.
drop policy if exists flight_profiles_select_own on public.flight_profiles;
create policy flight_profiles_select_own
  on public.flight_profiles for select
  using (auth.uid() = user_id);

drop policy if exists flight_profiles_insert_own on public.flight_profiles;
create policy flight_profiles_insert_own
  on public.flight_profiles for insert
  with check (auth.uid() = user_id);

drop policy if exists flight_profiles_update_own on public.flight_profiles;
create policy flight_profiles_update_own
  on public.flight_profiles for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Keep updated_at honest on every write.
create or replace function public.flight_profiles_touch()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_flight_profiles_touch on public.flight_profiles;
create trigger trg_flight_profiles_touch
  before update on public.flight_profiles
  for each row execute function public.flight_profiles_touch();

notify pgrst, 'reload schema';
