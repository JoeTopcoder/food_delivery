-- Seat designator chosen at booking (Duffel seat service), shown on the pass.
-- Nullable: most bookings have no pre-selected seat (assigned at check-in).
ALTER TABLE flight_bookings
  ADD COLUMN IF NOT EXISTS seat text;

NOTIFY pgrst, 'reload schema';
