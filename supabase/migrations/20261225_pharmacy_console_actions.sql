-- Console action RPCs so the pharmacy dashboard buttons persist to the DB:
--   • pharmacy_set_accepting_orders — the Open/Closed + Hours "Prescription orders" toggle
--   • pharmacy_resolve_return       — the Returns tab (bag received / seal broken)
-- Both gated on can_manage_pharmacy (owner / manager / pharmacist staff) and audited.

CREATE OR REPLACE FUNCTION public.pharmacy_set_accepting_orders(
  p_pharmacy uuid, p_accepting boolean)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  IF p_pharmacy IS NULL OR NOT public.can_manage_pharmacy(p_pharmacy) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  UPDATE public.pharmacies
     SET accepting_orders = p_accepting, updated_at = now()
   WHERE id = p_pharmacy;
  PERFORM public.pharmacy_audit(
    'pharmacy.accepting_orders', 'pharmacy', p_pharmacy, p_pharmacy, 'pharmacist',
    'success', jsonb_build_object('accepting', p_accepting));
  RETURN p_accepting;
END; $function$;

CREATE OR REPLACE FUNCTION public.pharmacy_resolve_return(
  p_delivery uuid, p_action text)
 RETURNS public.pharmacy_deliveries LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE d public.pharmacy_deliveries; v_new text;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF d.pharmacy_id IS NULL OR NOT public.can_manage_pharmacy(d.pharmacy_id) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  v_new := CASE p_action
             WHEN 'returned'    THEN 'returned'
             WHEN 'seal_broken' THEN 'failed'
             ELSE NULL END;
  IF v_new IS NULL THEN RAISE EXCEPTION 'bad_action' USING ERRCODE = '22023'; END IF;
  UPDATE public.pharmacy_deliveries
     SET status = v_new, updated_at = now()
   WHERE id = p_delivery RETURNING * INTO d;
  PERFORM public.pharmacy_audit(
    'delivery.return.'||p_action, 'delivery', p_delivery, d.pharmacy_id, 'pharmacist',
    'success', jsonb_build_object('new_status', v_new));
  RETURN d;
END; $function$;

GRANT EXECUTE ON FUNCTION public.pharmacy_set_accepting_orders(uuid, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.pharmacy_resolve_return(uuid, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
