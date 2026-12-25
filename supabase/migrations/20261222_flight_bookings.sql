-- Flight bookings made via the Duffel flight module. One row per Duffel order,
-- so the Trips tab can list a customer's real bookings.
create table if not exists public.flight_bookings (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references auth.users(id) on delete cascade,
  duffel_order_id   text not null,
  booking_reference text,
  total_amount      numeric,
  total_currency    text,
  origin            text,
  destination       text,
  departing_at      timestamptz,
  carrier           text,
  status            text not null default 'confirmed',
  raw               jsonb,
  created_at        timestamptz not null default now()
);

create unique index if not exists flight_bookings_order_uidx
  on public.flight_bookings(duffel_order_id);
create index if not exists flight_bookings_user_idx
  on public.flight_bookings(user_id, created_at desc);

alter table public.flight_bookings enable row level security;

-- A customer sees and writes only their own bookings.
drop policy if exists flight_bookings_select_own on public.flight_bookings;
create policy flight_bookings_select_own on public.flight_bookings
  for select using (auth.uid() = user_id);

drop policy if exists flight_bookings_insert_own on public.flight_bookings;
create policy flight_bookings_insert_own on public.flight_bookings
  for insert with check (auth.uid() = user_id);

notify pgrst, 'reload schema';
