-- ============================================================================
-- HotBite Rides — Phase 7: settlement (cash + card).
-- One settlement per ride, idempotent, authoritative per-ride on ride_requests.
--   CARD: platform captured the fare via Stripe -> driver is OWED 85%, booked
--         into driver_earnings so it rolls into the driver's "amount owed".
--   CASH: driver already holds the fare -> driver OWES the platform the 15%
--         commission, recorded via the audited apply_driver_float_change (+).
-- Money on ride_requests is cents; drivers.cash_float / driver_earnings are $.
-- ============================================================================

-- Per-ride settlement snapshot.
ALTER TABLE public.ride_requests
  ADD COLUMN IF NOT EXISTS commission_cents integer,
  ADD COLUMN IF NOT EXISTS driver_earnings_cents integer,
  ADD COLUMN IF NOT EXISTS settled_at timestamptz;

-- Let ride earnings live in the same ledger the driver payout screens read.
ALTER TABLE public.driver_earnings
  ADD COLUMN IF NOT EXISTS ride_id uuid REFERENCES public.ride_requests(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_driver_earnings_ride ON public.driver_earnings(ride_id) WHERE ride_id IS NOT NULL;

-- ── settle_ride: the single money-moving step, idempotent ───────────────────
-- Called in-txn by complete_ride for CASH; called by the Stripe edge function
-- (service_role) AFTER a successful capture for CARD.
CREATE OR REPLACE FUNCTION public.settle_ride(p_ride_id uuid)
RETURNS TABLE (commission_cents integer, driver_earnings_cents integer, method text, settled boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_r public.ride_requests%ROWTYPE;
  v_pct numeric;
  v_final_cents integer;
  v_comm_cents integer;
  v_drv_cents integer;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;

  -- Idempotency: never settle twice.
  IF v_r.settled THEN
    RETURN QUERY SELECT v_r.commission_cents, v_r.driver_earnings_cents, v_r.payment_method, true; RETURN;
  END IF;
  IF v_r.ride_status <> 'ride_completed' THEN RAISE EXCEPTION 'ride_not_completed'; END IF;
  IF v_r.driver_id IS NULL OR v_r.final_fare IS NULL THEN RAISE EXCEPTION 'nothing_to_settle'; END IF;

  SELECT commission_percent INTO v_pct FROM public.ride_settings WHERE id = 1;
  v_final_cents := round(v_r.final_fare * 100)::integer;
  v_comm_cents  := round(v_final_cents * v_pct / 100.0)::integer;
  v_drv_cents   := v_final_cents - v_comm_cents;

  IF COALESCE(v_r.payment_method,'cash') = 'cash' THEN
    -- Driver holds the cash and owes the platform its commission (+ = owes).
    PERFORM public.apply_driver_float_change(
      v_r.driver_id, (v_comm_cents/100.0), 'ride_commission', NULL,
      'Ride commission owed to platform — ride ' || p_ride_id::text);
  ELSE
    -- Platform captured the fare; book the driver's share as owed (payable later).
    INSERT INTO public.driver_earnings
      (driver_id, ride_id, base_pay, total_payout, distance_km, earned_at)
    VALUES (v_r.driver_id, p_ride_id, (v_drv_cents/100.0), (v_drv_cents/100.0),
            COALESCE(v_r.distance_km,0), now());
  END IF;

  UPDATE public.ride_requests
    SET settled = true, settled_at = now(),
        commission_cents = v_comm_cents, driver_earnings_cents = v_drv_cents,
        payment_status = CASE WHEN COALESCE(payment_method,'cash')='cash' THEN 'cash_collected' ELSE 'paid' END
    WHERE id = p_ride_id;

  INSERT INTO public.ride_events(ride_id, event_type, to_status, detail)
    VALUES (p_ride_id, 'settled', v_r.ride_status,
            jsonb_build_object('method', COALESCE(v_r.payment_method,'cash'),
                               'commission_cents', v_comm_cents, 'driver_cents', v_drv_cents));

  RETURN QUERY SELECT v_comm_cents, v_drv_cents, COALESCE(v_r.payment_method,'cash'), true;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.settle_ride(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.settle_ride(uuid) TO service_role;
-- NOTE: not granted to `authenticated`. Cash settlement runs inside complete_ride
-- (SECURITY DEFINER); card settlement runs from the Stripe edge fn (service_role).

-- ── wire complete_ride to settle CASH rides immediately ─────────────────────
CREATE OR REPLACE FUNCTION public.complete_ride(p_ride_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_r public.ride_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_r.driver_id IS DISTINCT FROM v_drv THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_r.ride_status <> 'ride_started' THEN RAISE EXCEPTION 'bad_state'; END IF;
  UPDATE public.ride_requests SET ride_status='ride_completed', completed_at=now() WHERE id = p_ride_id;
  UPDATE public.driver_availability SET current_job_type=NULL, current_job_id=NULL, updated_at=now()
    WHERE driver_id = v_drv AND current_job_id = p_ride_id;
  INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status) VALUES (p_ride_id,'ride_completed',auth.uid(),'ride_completed');
  -- Cash settles right away; card waits for the Stripe capture (edge fn calls settle_ride).
  IF COALESCE(v_r.payment_method,'cash') = 'cash' THEN
    PERFORM public.settle_ride(p_ride_id);
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.complete_ride(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.complete_ride(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
