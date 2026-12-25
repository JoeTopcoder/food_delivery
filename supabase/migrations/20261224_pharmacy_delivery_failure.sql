-- Driver-reported delivery failure / return-required for pharmacy deliveries.
-- Drivers have NO direct write to pharmacy_deliveries (RLS deliberately excludes
-- them so pickup/delivery PINs never leak), so this SECURITY DEFINER RPC is the
-- only path. It pins the caller to the assigned driver, enforces a valid state,
-- flips the delivery to 'failed' or 'return_required', logs an event + audit. It
-- never touches clinical data and does not mark the order delivered.

CREATE OR REPLACE FUNCTION public.report_pharmacy_delivery_failure(
  p_delivery_id uuid,
  p_reason text,
  p_requires_return boolean DEFAULT false
)
RETURNS pharmacy_deliveries
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  d public.pharmacy_deliveries;
  v_new_status text;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE='42501';
  END IF;
  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'reason_required' USING ERRCODE='22023';
  END IF;

  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;
  IF d.driver_id <> auth.uid() THEN
    RAISE EXCEPTION 'not_your_delivery' USING ERRCODE='42501';
  END IF;
  IF d.status NOT IN ('assigned','arrived_pickup','picked_up','in_transit') THEN
    RAISE EXCEPTION 'invalid_state' USING ERRCODE='22023';
  END IF;

  -- A package already collected by the driver must be returned to the pharmacy;
  -- a failure before pickup is just a plain failure.
  v_new_status := CASE
    WHEN p_requires_return OR d.status IN ('picked_up','in_transit')
      THEN 'return_required'
    ELSE 'failed'
  END;

  UPDATE public.pharmacy_deliveries
     SET status = v_new_status, updated_at = now()
   WHERE id = p_delivery_id
   RETURNING * INTO d;

  INSERT INTO public.pharmacy_delivery_events (delivery_id, event, actor_role, meta)
  VALUES (d.id, v_new_status, 'driver',
          jsonb_build_object('reason', left(p_reason, 500)));

  PERFORM public.pharmacy_audit(
    'delivery.failed', 'delivery', d.id, d.pharmacy_id, 'driver', 'success', NULL);

  RETURN d;
END;
$function$;

REVOKE ALL ON FUNCTION public.report_pharmacy_delivery_failure(uuid, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.report_pharmacy_delivery_failure(uuid, text, boolean) TO authenticated;

NOTIFY pgrst, 'reload schema';
