-- Admin: reschedule an order's scheduled delivery/pickup time.
-- Mirrors the other admin_* order actions (require_admin gate, service definer,
-- REVOKE from public/anon, GRANT to authenticated). Used by the "Reschedule
-- Order" control in the admin order Options menu so support can fix a customer's
-- wrong scheduled time without a manual SQL update.
--
-- p_scheduled_for is a UTC instant (the app stores scheduled_for in UTC and
-- displays it in Jamaica time). Pass NULL to clear the schedule (order reverts
-- to an ASAP order).

CREATE OR REPLACE FUNCTION public.admin_reschedule_order(
  p_order_id uuid, p_scheduled_for timestamptz, p_admin_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $fn$
DECLARE
  v_admin  uuid;
  v_status text;
BEGIN
  v_admin := public.require_admin(p_admin_id);

  SELECT status INTO v_status FROM orders WHERE id = p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;

  -- Can't reschedule something already finished or killed.
  IF v_status IN ('delivered','completed','cancelled','canceled','refunded','expired') THEN
    RAISE EXCEPTION 'Cannot reschedule a % order', v_status;
  END IF;

  -- Guard against obviously-wrong past times (allow a small grace for clock skew).
  IF p_scheduled_for IS NOT NULL AND p_scheduled_for < now() - interval '5 minutes' THEN
    RAISE EXCEPTION 'Scheduled time is in the past';
  END IF;

  UPDATE orders
     SET scheduled_for = p_scheduled_for,
         is_scheduled  = (p_scheduled_for IS NOT NULL),
         updated_at    = now()
   WHERE id = p_order_id;

  RETURN jsonb_build_object(
    'ok', true,
    'scheduled_for', p_scheduled_for,
    'is_scheduled', (p_scheduled_for IS NOT NULL));
END; $fn$;

REVOKE ALL ON FUNCTION public.admin_reschedule_order(uuid,timestamptz,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reschedule_order(uuid,timestamptz,uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
