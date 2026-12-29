-- ─────────────────────────────────────────────────────────────────────────────
-- Fix: ride_driver_requests.status check constraint missing 'withdrawn'
--
-- The original rides module created ride_driver_requests with
--   CHECK (status IN ('pending','accepted','rejected','expired'))
-- but the bidding lifecycle (accept_ride_offer withdrawing losing bids,
-- cancel/decline paths, driver re-bids) sets status = 'withdrawn' (and
-- 'offered'/'declined' in places). The constraint was never widened, so
-- accept_ride_offer() threw 23514 ("violates check constraint
-- ride_driver_requests_status_check") when a passenger chose a driver —
-- every driver selection failed.
--
-- Widen the constraint to the full set the code actually uses.
-- ─────────────────────────────────────────────────────────────────────────────

ALTER TABLE public.ride_driver_requests
  DROP CONSTRAINT IF EXISTS ride_driver_requests_status_check;

ALTER TABLE public.ride_driver_requests
  ADD CONSTRAINT ride_driver_requests_status_check
  CHECK (status IN (
    'pending',     -- a live bid awaiting the passenger
    'offered',     -- legacy dispatch offer
    'accepted',    -- the winning bid (unique per ride)
    'rejected',    -- passenger/driver rejected
    'declined',    -- driver declined the request
    'expired',     -- offer TTL elapsed
    'withdrawn'    -- superseded when another bid is accepted / ride cancelled
  ));

NOTIFY pgrst, 'reload schema';
