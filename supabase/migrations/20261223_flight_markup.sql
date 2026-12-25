-- Flight markup (HotBite's margin on flights sold via Duffel).
--
-- The markup RULE is server-side only: the `duffel` edge function reads these
-- app_config keys and returns a `sell_amount` (what the customer pays) next to
-- `total_amount` (the real Duffel net we pay Duffel). The app charges the card
-- the sell amount and pays Duffel the net; margin = sell - net.
--
--   flight_markup_pct            fare markup %, clamped 0-25 in the function
--   flight_ancillary_markup_pct  seats + bags markup %
--   flight_markup_enabled        master on/off
--
-- Tune these from admin / the Table Editor; no app rebuild or redeploy needed.

INSERT INTO app_config (key, value, value_type)
VALUES
  ('flight_markup_pct',           '15',   'number'),
  ('flight_ancillary_markup_pct', '25',   'number'),
  ('flight_markup_enabled',       'true', 'boolean')
ON CONFLICT (key) DO NOTHING;

-- What the customer actually paid us (fare + add-ons, markup included). Kept
-- beside flight_bookings.total_amount (the Duffel net) so each booking records
-- both the cost and the take.
ALTER TABLE flight_bookings
  ADD COLUMN IF NOT EXISTS amount_paid numeric;

NOTIFY pgrst, 'reload schema';
