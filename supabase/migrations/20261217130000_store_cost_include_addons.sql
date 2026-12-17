-- BUG: the "Restaurant cost (driver pays)" (orders.restaurant_cost_total) only
-- summed order_items.cost_price * quantity (the BASE item cost). Paid add-ons /
-- sides (e.g. Fish +$200, Soda +$250) were ignored, so the driver handed the
-- restaurant too little cash — the add-on money never reached the store cost.
--
-- Fix: the add-on money on a line = order_items.subtotal - price*quantity (the
-- client already folds sides into subtotal). We strip the restaurant's driver-pay
-- markup off that add-on money (same ÷(1+markup%) rule fill_order_item_cost uses
-- on the base) and add it to the store cost. Using subtotal (not order_item_sides)
-- means it mirrors whatever quantity logic the client applied.

CREATE OR REPLACE FUNCTION public.sync_order_cost_total()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_order      uuid := COALESCE(NEW.order_id, OLD.order_id);
  v_restaurant uuid;
  v_markup     numeric;
BEGIN
  SELECT restaurant_id INTO v_restaurant FROM orders WHERE id = v_order;

  SELECT COALESCE(
           r.driver_pay_markup_percent,
           (SELECT value::numeric FROM app_config WHERE key = 'driver_pay_markup_percent'),
           0)
    INTO v_markup
  FROM restaurants r WHERE r.id = v_restaurant;

  UPDATE orders o
  SET restaurant_cost_total = (
        SELECT COALESCE(SUM(
                 oi.cost_price * oi.quantity
                 + round(
                     (GREATEST(COALESCE(oi.subtotal, 0) - COALESCE(oi.price, 0) * oi.quantity, 0)
                      / (1 + COALESCE(v_markup, 0) / 100.0))::numeric, 2)
               ), 0)
        FROM order_items oi WHERE oi.order_id = v_order)
  WHERE o.id = v_order;
  RETURN NULL;
END;
$function$;

-- Re-sync should also fire when a line's price/subtotal change, not only
-- cost_price/quantity (the add-on money lives in subtotal).
CREATE OR REPLACE TRIGGER trg_sync_order_cost_total
  AFTER INSERT OR DELETE OR UPDATE OF cost_price, quantity, subtotal, price
  ON public.order_items
  FOR EACH ROW EXECUTE FUNCTION sync_order_cost_total();

-- Backfill every order's restaurant_cost_total with the corrected formula.
UPDATE orders o
SET restaurant_cost_total = sub.total
FROM (
  SELECT oi.order_id,
         SUM(
           oi.cost_price * oi.quantity
           + round(
               (GREATEST(COALESCE(oi.subtotal, 0) - COALESCE(oi.price, 0) * oi.quantity, 0)
                / (1 + COALESCE(
                      (SELECT COALESCE(r.driver_pay_markup_percent,
                                       (SELECT value::numeric FROM app_config WHERE key = 'driver_pay_markup_percent'),
                                       0)
                         FROM restaurants r
                        WHERE r.id = (SELECT restaurant_id FROM orders WHERE id = oi.order_id)),
                      0) / 100.0))::numeric, 2)
         ) AS total
  FROM order_items oi
  GROUP BY oi.order_id
) sub
WHERE o.id = sub.order_id
  AND COALESCE(o.restaurant_cost_total, -1) IS DISTINCT FROM sub.total;

NOTIFY pgrst, 'reload schema';
