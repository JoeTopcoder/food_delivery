-- Duffel Stays (accommodation) bookings the customer actually made.
-- Mirrors flight_bookings: flat columns for the list view, amount_paid is what
-- the customer paid us (markup included); total_amount is the Duffel net.

CREATE TABLE IF NOT EXISTS public.stay_bookings (
  id                     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id                uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  duffel_booking_id      text NOT NULL,
  reference              text,
  status                 text NOT NULL DEFAULT 'confirmed',
  accommodation_name     text,
  address                text,
  city                   text,
  photo_url              text,
  check_in_date          date,
  check_out_date         date,
  rooms                  int,
  guest_name             text,
  total_amount           numeric,       -- Duffel net
  total_currency         text,
  amount_paid            numeric,       -- what the customer paid us (markup incl.)
  stripe_payment_intent_id text,
  key_collection         text,
  created_at             timestamptz NOT NULL DEFAULT now(),
  UNIQUE (duffel_booking_id)
);

ALTER TABLE public.stay_bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stay_bookings REPLICA IDENTITY FULL;

DROP POLICY IF EXISTS stay_bookings_select_own ON public.stay_bookings;
CREATE POLICY stay_bookings_select_own ON public.stay_bookings
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS stay_bookings_insert_own ON public.stay_bookings;
CREATE POLICY stay_bookings_insert_own ON public.stay_bookings
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS stay_bookings_update_own ON public.stay_bookings;
CREATE POLICY stay_bookings_update_own ON public.stay_bookings
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Realtime so a new booking appears without a manual refresh.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'stay_bookings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.stay_bookings;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
