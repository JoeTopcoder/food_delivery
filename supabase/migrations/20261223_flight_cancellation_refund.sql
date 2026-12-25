-- Customer-initiated flight cancellation: fee + real card refund.
--
-- Policy: when a customer cancels an upcoming, Duffel-cancellable booking, we
-- cancel at Duffel (which refunds us the net, minus any airline penalty) and
-- refund the customer's card the Duffel net refund MINUS a flat cancellation
-- fee, capped at what they actually paid. HotBite keeps its markup + the fee.
--
--   flight_cancellation_fee   flat admin fee kept on cancellation (fare currency)

INSERT INTO app_config (key, value, value_type)
VALUES ('flight_cancellation_fee', '15', 'number')
ON CONFLICT (key) DO NOTHING;

-- The Stripe PaymentIntent that charged the customer, so we can refund that
-- exact charge later. Null for test-mode bookings (no real charge).
ALTER TABLE flight_bookings
  ADD COLUMN IF NOT EXISTS stripe_payment_intent_id text;

NOTIFY pgrst, 'reload schema';
