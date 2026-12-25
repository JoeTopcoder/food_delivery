-- Flight module: travellers a user saves to reuse across bookings.
-- Own-row RLS; one logical traveller per (user_id, traveller_id), where
-- traveller_id is the stable id the app assigns (the account holder's own
-- record included). Passport fields are the traveller's own data, readable
-- only by that user.

create table if not exists public.flight_travellers (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references auth.users(id) on delete cascade,
  traveller_id       text not null,
  title              text,
  first_name         text,
  last_name          text,
  traveller_type     text,            -- TravellerType.name: adult/child/infant
  date_of_birth      date,
  nationality        text,
  passport_number    text,
  passport_expiry    date,
  is_account_holder  boolean not null default false,
  updated_at         timestamptz not null default now(),
  unique (user_id, traveller_id)
);

create index if not exists flight_travellers_user_idx
  on public.flight_travellers (user_id);

alter table public.flight_travellers enable row level security;

drop policy if exists flight_travellers_select_own on public.flight_travellers;
create policy flight_travellers_select_own
  on public.flight_travellers for select
  using (auth.uid() = user_id);

drop policy if exists flight_travellers_insert_own on public.flight_travellers;
create policy flight_travellers_insert_own
  on public.flight_travellers for insert
  with check (auth.uid() = user_id);

drop policy if exists flight_travellers_update_own on public.flight_travellers;
create policy flight_travellers_update_own
  on public.flight_travellers for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists flight_travellers_delete_own on public.flight_travellers;
create policy flight_travellers_delete_own
  on public.flight_travellers for delete
  using (auth.uid() = user_id);

create or replace function public.flight_travellers_touch()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_flight_travellers_touch on public.flight_travellers;
create trigger trg_flight_travellers_touch
  before update on public.flight_travellers
  for each row execute function public.flight_travellers_touch();

notify pgrst, 'reload schema';
