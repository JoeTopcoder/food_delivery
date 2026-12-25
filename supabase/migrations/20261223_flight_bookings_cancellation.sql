-- Cancellation details + make bookings realtime so a cancelled flight moves to
-- the Cancelled tab the moment it's confirmed.
ALTER TABLE flight_bookings
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS refund_amount numeric,
  ADD COLUMN IF NOT EXISTS refund_currency text;

-- Realtime membership (streams only fire for tables in this publication;
-- RLS still applies, so each user sees only their own rows).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'flight_bookings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE flight_bookings;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
