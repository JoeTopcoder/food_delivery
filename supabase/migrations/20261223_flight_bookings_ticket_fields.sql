-- Extra fields so a booked flight can render as a full boarding pass
-- (passenger, flight number, arrival, cabin, city names). All nullable so
-- existing rows and partial data are fine.

alter table public.flight_bookings
  add column if not exists passenger_name text,
  add column if not exists flight_number  text,
  add column if not exists arriving_at    timestamptz,
  add column if not exists cabin          text,
  add column if not exists origin_city    text,
  add column if not exists destination_city text;

notify pgrst, 'reload schema';
