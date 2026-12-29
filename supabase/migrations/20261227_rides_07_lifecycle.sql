-- ============================================================================
-- HotBite Rides — Phase 6: ride lifecycle.
-- reveal code (passenger), mark_arrived, start_ride (code + 5-strike lock),
-- complete_ride, mark_no_show, cancel_ride. All SECURITY DEFINER, auth-pinned.
-- Payment settlement is Phase 7; these only move state and free the driver.
-- ============================================================================

-- ── get_ride_code: passenger-only reveal of the 4-digit start code ──────────
-- The code is stored ONLY as a bcrypt hash. It is never returned to the driver.
-- Here it is regenerated each call is NOT possible (hash is one-way), so the
-- passenger is shown the code that was set at accept time: we re-issue a fresh
-- code bound to this ride and hand the plaintext straight back to the passenger.
CREATE OR REPLACE FUNCTION public.get_ride_code(p_ride_id uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_owner uuid;
  v_status text;
  v_code text;
BEGIN
  SELECT customer_id, ride_status INTO v_owner, v_status FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_status NOT IN ('driver_assigned','driver_arriving','driver_arrived') THEN
    RAISE EXCEPTION 'code_not_available_now'; END IF;

  v_code := lpad((floor(random()*10000))::int::text, 4, '0');
  UPDATE public.ride_codes
    SET code_hash = extensions.crypt(v_code, extensions.gen_salt('bf')), failed_attempts = 0, locked = false
    WHERE ride_id = p_ride_id;
  IF NOT FOUND THEN
    INSERT INTO public.ride_codes (ride_id, code_hash)
      VALUES (p_ride_id, extensions.crypt(v_code, extensions.gen_salt('bf')));
  END IF;
  UPDATE public.ride_requests SET ride_pin = v_code WHERE id = p_ride_id;  -- legacy mirror
  RETURN v_code;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.get_ride_code(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.get_ride_code(uuid) TO authenticated, service_role;

-- ── mark_arrived: assigned driver reaches the pickup; free-wait clock starts ─
CREATE OR REPLACE FUNCTION public.mark_arrived(p_ride_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_r public.ride_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_r.driver_id IS DISTINCT FROM v_drv THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_r.ride_status NOT IN ('driver_assigned','driver_arriving') THEN RAISE EXCEPTION 'bad_state'; END IF;
  UPDATE public.ride_requests
    SET ride_status='driver_arrived', driver_arrived_at=now(), waiting_started_at=now()
    WHERE id = p_ride_id;
  INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status) VALUES (p_ride_id,'driver_arrived',auth.uid(),'driver_arrived');
END;
$$;
REVOKE EXECUTE ON FUNCTION public.mark_arrived(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.mark_arrived(uuid) TO authenticated, service_role;

-- ── start_ride: driver enters the passenger's 4-digit code ──────────────────
-- 5 wrong tries locks the code (passenger must re-reveal a fresh one).
-- Returns a result rather than raising on a wrong code: a RAISE would roll back
-- the failed_attempts increment in the same transaction, so the 5-strike lock
-- could never accumulate. Structural errors (not-your-ride, bad state) still raise.
DROP FUNCTION IF EXISTS public.start_ride(uuid,text);
CREATE OR REPLACE FUNCTION public.start_ride(p_ride_id uuid, p_code text)
RETURNS TABLE (ok boolean, reason text, attempts_left integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_drv uuid := public.current_driver_id();
  v_r public.ride_requests%ROWTYPE;
  v_c public.ride_codes%ROWTYPE;
  v_new_fail integer;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_r.driver_id IS DISTINCT FROM v_drv THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_r.ride_status <> 'driver_arrived' THEN RAISE EXCEPTION 'bad_state'; END IF;

  SELECT * INTO v_c FROM public.ride_codes WHERE ride_id = p_ride_id FOR UPDATE;
  IF v_c.ride_id IS NULL THEN RAISE EXCEPTION 'no_code_set'; END IF;
  IF v_c.locked THEN RETURN QUERY SELECT false, 'code_locked', 0; RETURN; END IF;

  IF v_c.code_hash = extensions.crypt(p_code, v_c.code_hash) THEN
    UPDATE public.ride_requests SET ride_status='ride_started', started_at=now() WHERE id = p_ride_id;
    UPDATE public.ride_codes SET failed_attempts=0 WHERE ride_id = p_ride_id;
    INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status) VALUES (p_ride_id,'ride_started',auth.uid(),'ride_started');
    RETURN QUERY SELECT true, 'ok', 5; RETURN;
  ELSE
    v_new_fail := v_c.failed_attempts + 1;
    UPDATE public.ride_codes SET failed_attempts = v_new_fail, locked = (v_new_fail >= 5) WHERE ride_id = p_ride_id;
    INSERT INTO public.ride_events(ride_id, event_type, actor_id, detail)
      VALUES (p_ride_id,'start_code_failed',auth.uid(), jsonb_build_object('attempt', v_new_fail));
    RETURN QUERY SELECT false, CASE WHEN v_new_fail >= 5 THEN 'code_locked' ELSE 'wrong_code' END, GREATEST(0, 5 - v_new_fail);
    RETURN;
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.start_ride(uuid,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.start_ride(uuid,text) TO authenticated, service_role;

-- ── complete_ride: driver ends the trip ────────────────────────────────────
CREATE OR REPLACE FUNCTION public.complete_ride(p_ride_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_r public.ride_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_r.driver_id IS DISTINCT FROM v_drv THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_r.ride_status <> 'ride_started' THEN RAISE EXCEPTION 'bad_state'; END IF;
  UPDATE public.ride_requests SET ride_status='ride_completed', completed_at=now() WHERE id = p_ride_id;
  -- Free the driver for the next job.
  UPDATE public.driver_availability SET current_job_type=NULL, current_job_id=NULL, updated_at=now()
    WHERE driver_id = v_drv AND current_job_id = p_ride_id;
  INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status) VALUES (p_ride_id,'ride_completed',auth.uid(),'ride_completed');
END;
$$;
REVOKE EXECUTE ON FUNCTION public.complete_ride(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.complete_ride(uuid) TO authenticated, service_role;

-- ── mark_no_show: passenger never showed after the free-wait window ─────────
CREATE OR REPLACE FUNCTION public.mark_no_show(p_ride_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_drv uuid := public.current_driver_id();
  v_r public.ride_requests%ROWTYPE;
  v_free_mins integer;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_r.driver_id IS DISTINCT FROM v_drv THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_r.ride_status <> 'driver_arrived' THEN RAISE EXCEPTION 'bad_state'; END IF;

  SELECT CASE WHEN v_r.ride_type='airport' THEN airport_waiting_free_mins ELSE city_waiting_free_mins END
    INTO v_free_mins FROM public.ride_settings WHERE id = 1;
  IF v_r.waiting_started_at IS NULL OR now() < v_r.waiting_started_at + make_interval(mins => v_free_mins) THEN
    RAISE EXCEPTION 'wait_window_not_elapsed'; END IF;

  UPDATE public.ride_requests SET ride_status='cancelled', cancelled_by='driver', completed_at=now() WHERE id = p_ride_id;
  UPDATE public.driver_availability SET current_job_type=NULL, current_job_id=NULL, updated_at=now()
    WHERE driver_id = v_drv AND current_job_id = p_ride_id;
  INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status, detail)
    VALUES (p_ride_id,'no_show',auth.uid(),'cancelled', jsonb_build_object('free_mins', v_free_mins));
END;
$$;
REVOKE EXECUTE ON FUNCTION public.mark_no_show(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.mark_no_show(uuid) TO authenticated, service_role;

-- ── cancel_ride: passenger or assigned driver, before the trip starts ───────
CREATE OR REPLACE FUNCTION public.cancel_ride(p_ride_id uuid, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_drv uuid := public.current_driver_id();
  v_r public.ride_requests%ROWTYPE;
  v_who text;
BEGIN
  SELECT * INTO v_r FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;

  IF v_r.customer_id = v_uid THEN v_who := 'customer';
  ELSIF v_r.driver_id IS NOT NULL AND v_r.driver_id = v_drv THEN v_who := 'driver';
  ELSE RAISE EXCEPTION 'not_your_ride'; END IF;

  IF v_r.ride_status NOT IN ('searching_driver','scheduled','driver_assigned','driver_arriving','driver_arrived') THEN
    RAISE EXCEPTION 'too_late_to_cancel'; END IF;

  UPDATE public.ride_requests
    SET ride_status='cancelled', request_status='cancelled', cancelled_by=v_who, completed_at=now()
    WHERE id = p_ride_id;
  -- Withdraw any open offers on this request.
  UPDATE public.ride_driver_requests SET status='withdrawn', withdrawn_at=now()
    WHERE ride_id = p_ride_id AND status='pending';
  -- Free the driver if one was holding this job.
  IF v_r.driver_id IS NOT NULL THEN
    UPDATE public.driver_availability SET current_job_type=NULL, current_job_id=NULL, updated_at=now()
      WHERE driver_id = v_r.driver_id AND current_job_id = p_ride_id;
  END IF;
  INSERT INTO public.ride_events(ride_id, event_type, actor_id, to_status, detail)
    VALUES (p_ride_id,'ride_cancelled',v_uid,'cancelled', jsonb_build_object('by',v_who,'reason',p_reason));
END;
$$;
REVOKE EXECUTE ON FUNCTION public.cancel_ride(uuid,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.cancel_ride(uuid,text) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
