-- Admin reschedule: drop the "scheduled time is in the past" guard.
-- It was raising P0001 on valid same-day times when client/clock skew produced
-- an edge case, and for a trusted admin action there's no need to forbid a past
-- time (an admin may be correcting or backfilling a slot). The only guard kept
-- is refusing to reschedule an order that's already finished/cancelled.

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

  IF v_status IN ('delivered','completed','cancelled','canceled','refunded','expired') THEN
    RAISE EXCEPTION 'Cannot reschedule a % order', v_status;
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

NOTIFY pgrst, 'reload schema';
