-- flight_bookings had only INSERT + SELECT policies, no UPDATE. The app's
-- cancellation flow (markCancelled / reconcileCancellations) updates a row's
-- status to 'cancelled' and writes the refund fields — but with no UPDATE
-- policy, RLS silently denied the write (0 rows changed, no error), so a
-- cancelled flight stayed 'confirmed' and kept showing in the Upcoming tab.
--
-- Allow the owner to update their own booking rows. The money truth lives in
-- Stripe/Duffel (refunds are issued and capped server-side), so these columns
-- are the customer's own display/status data; owner-scoped UPDATE is safe.
CREATE POLICY flight_bookings_update_own ON public.flight_bookings
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Correct the rows this bug stranded: orders that are cancelled at Duffel but
-- still read 'confirmed' here because the app's flip was being denied. Verified
-- cancelled at Duffel (get_order returned a cancelled_at for each). Only flips
-- rows still marked confirmed; the cancelled_at is Duffel's own timestamp.
UPDATE public.flight_bookings AS fb
SET status = 'cancelled',
    cancelled_at = v.cancelled_at
FROM (VALUES
  ('ord_0000BDkOgCqAM5WJR8xm5A', timestamptz '2026-12-23T16:14:07.262130Z'),
  ('ord_0000BDkMmF4NytZSkme0EW', timestamptz '2026-12-23T15:22:45.978270Z'),
  ('ord_0000BDkIo692Pq8czBztIW', timestamptz '2026-12-23T15:22:56.982029Z'),
  ('ord_0000BDjfqAhqZEemyyUCxs', timestamptz '2026-12-23T14:05:02.222130Z')
) AS v(duffel_order_id, cancelled_at)
WHERE fb.duffel_order_id = v.duffel_order_id
  AND fb.status <> 'cancelled';

NOTIFY pgrst, 'reload schema';
