-- Duffel Cars (rental) bookings the customer actually made.
-- amount_paid is what the customer paid us (prepaid rates, markup included);
-- total_amount is the Duffel net. Postpaid/guarantee rates have amount_paid NULL.

CREATE TABLE IF NOT EXISTS public.car_bookings (
  id                       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id                  uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  duffel_booking_id        text NOT NULL,
  reference                text,
  status                   text NOT NULL DEFAULT 'confirmed',
  vehicle_name             text,
  vehicle_image_url        text,
  payment_type             text,
  pickup_location          text,
  dropoff_location         text,
  pickup_date              date,
  pickup_time              text,
  dropoff_date             date,
  dropoff_time             text,
  driver_name              text,
  total_amount             numeric,
  total_currency           text,
  amount_paid              numeric,
  stripe_payment_intent_id text,
  created_at               timestamptz NOT NULL DEFAULT now(),
  UNIQUE (duffel_booking_id)
);

ALTER TABLE public.car_bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.car_bookings REPLICA IDENTITY FULL;

DROP POLICY IF EXISTS car_bookings_select_own ON public.car_bookings;
CREATE POLICY car_bookings_select_own ON public.car_bookings
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS car_bookings_insert_own ON public.car_bookings;
CREATE POLICY car_bookings_insert_own ON public.car_bookings
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS car_bookings_update_own ON public.car_bookings;
CREATE POLICY car_bookings_update_own ON public.car_bookings
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'car_bookings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.car_bookings;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
