-- Store the full booked order so the app can show an Arajet-style booking
-- detail: every passenger (name + DOB), every flight leg with times/fare/
-- baggage, each passenger's seat, and the fare/taxes/total breakdown. Written
-- by FlightBookingsService.saveOrder at booking time. Older bookings have NULL
-- here and fall back to the compact summary built from the flat columns.
ALTER TABLE public.flight_bookings
  ADD COLUMN IF NOT EXISTS details jsonb;

NOTIFY pgrst, 'reload schema';
