-- Admin override for the amount a driver pays the restaurant in cash at the
-- store ("pay store"). That amount is orders.restaurant_cost_total, normally
-- summed from order_items.cost_price * quantity by trg_sync_order_cost_total.
-- This RPC lets an admin set the order-level total directly (e.g. when the
-- store charged a different cost than the configured markup implies).
--
-- NOTE: the sum trigger (sync_order_cost_total) only fires on order_items
-- changes, so a direct override here persists until an item is edited. If an
-- admin later edits order items, the total is recomputed from the items again.

CREATE OR REPLACE FUNCTION public.admin_set_order_store_cost(
  p_order_id uuid,
  p_new_cost numeric,
  p_admin_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_admin uuid;
  v_old   numeric;
  v_status text;
BEGIN
  v_admin := public.require_admin(p_admin_id);

  IF p_new_cost IS NULL OR p_new_cost < 0 THEN
    RAISE EXCEPTION 'Store cost must be >= 0';
  END IF;

  SELECT restaurant_cost_total, status
    INTO v_old, v_status
    FROM orders WHERE id = p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;

  UPDATE orders
     SET restaurant_cost_total = round(p_new_cost::numeric, 2),
         updated_at = now()
   WHERE id = p_order_id;

  RETURN jsonb_build_object(
    'ok', true,
    'restaurant_cost_total', round(p_new_cost::numeric, 2),
    'previous', v_old,
    'status', v_status
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_set_order_store_cost(uuid, numeric, uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_order_store_cost(uuid, numeric, uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
