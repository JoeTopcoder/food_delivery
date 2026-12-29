-- ─────────────────────────────────────────────────────────────────────────────
-- raise_ride_offer(): passenger raises their asking fare while the request is
-- still open (InDrive-style). Only the ride's owner, only while 'open', never
-- above the official fare, and never below the current offer (raises only).
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.raise_ride_offer(p_ride_id uuid, p_offer_cents integer)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $$
DECLARE
  v_uid      uuid := auth.uid();
  v_owner    uuid;
  v_status   text;
  v_official integer;
  v_floor    integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;

  SELECT customer_id, request_status, official_fare_cents, floor_cents
    INTO v_owner, v_status, v_official, v_floor
  FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;

  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid  THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_status <> 'open' THEN RAISE EXCEPTION 'ride_not_open'; END IF;
  IF v_official IS NOT NULL AND p_offer_cents > v_official THEN
    RAISE EXCEPTION 'offer_above_official';
  END IF;
  IF v_floor IS NOT NULL AND p_offer_cents < v_floor THEN
    RAISE EXCEPTION 'offer_below_floor';
  END IF;

  UPDATE public.ride_requests
     SET offer_cents = p_offer_cents, updated_at = now()
   WHERE id = p_ride_id;
END;
$$;

REVOKE ALL ON FUNCTION public.raise_ride_offer(uuid, integer) FROM public;
GRANT EXECUTE ON FUNCTION public.raise_ride_offer(uuid, integer) TO authenticated;

NOTIFY pgrst, 'reload schema';
