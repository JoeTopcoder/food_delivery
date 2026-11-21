-- ─────────────────────────────────────────────────────────────────────────
-- Driver pays the RESTAURANT COST, not the HotBite (marked-up) customer price.
--
-- Problem: a meal the restaurant charges $1200 for is sold on HotBite for
-- $1350. On a CASH_PAYMENT order the driver pays the restaurant in cash from
-- their float, but the driver saw / was debited the customer subtotal ($1350),
-- so HotBite's $150 markup leaked out of the driver's float.
--
-- Fix: split the two prices. Each order line snapshots a `cost_price` (what the
-- driver actually pays the restaurant), derived from an admin-set markup %:
--     cost = customer_price / (1 + markup/100)
-- with an optional explicit per-item override (menus.cost_price). The order's
-- `restaurant_cost_total` sums those, and that — not the customer subtotal — is
-- what the driver pays and what pay_restaurant_from_float debits.
--
-- Markup resolution order (admin-only; restaurants never see it):
--   restaurants.driver_pay_markup_percent  →  app_config.driver_pay_markup_percent  →  0
-- Markup 0 (the default) means cost = price, i.e. exactly the old behaviour, so
-- nothing changes until an admin configures a markup.
-- ─────────────────────────────────────────────────────────────────────────

-- 1. Schema
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS restaurant_cost_total numeric;
ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS cost_price numeric;   -- unit cost the driver pays
ALTER TABLE public.restaurants
  ADD COLUMN IF NOT EXISTS driver_pay_markup_percent numeric;  -- per-store override

INSERT INTO public.app_config (key, value)
VALUES ('driver_pay_markup_percent', '3')
ON CONFLICT (key) DO NOTHING;

-- 2. Fill each order line's cost_price at insert time (immutable snapshot).
CREATE OR REPLACE FUNCTION public.fill_order_item_cost()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_menu_cost  numeric;
  v_menu_price numeric;
  v_restaurant uuid;
  v_markup     numeric;
BEGIN
  -- Respect an explicitly supplied cost (e.g. admin edit).
  IF NEW.cost_price IS NOT NULL THEN
    RETURN NEW;
  END IF;

  SELECT cost_price, price INTO v_menu_cost, v_menu_price
  FROM menus WHERE id = NEW.menu_item_id;

  SELECT restaurant_id INTO v_restaurant
  FROM orders WHERE id = NEW.order_id;

  SELECT COALESCE(
           r.driver_pay_markup_percent,
           (SELECT value::numeric FROM app_config
             WHERE key = 'driver_pay_markup_percent'),
           0)
    INTO v_markup
  FROM restaurants r WHERE r.id = v_restaurant;

  IF v_menu_cost IS NOT NULL AND v_menu_cost > 0 THEN
    -- Explicit per-item restaurant price wins.
    NEW.cost_price := v_menu_cost;
  ELSIF COALESCE(v_markup, 0) > 0 AND NEW.price IS NOT NULL THEN
    -- Strip the markup off the customer unit price.
    NEW.cost_price := round((NEW.price / (1 + v_markup / 100.0))::numeric, 2);
  ELSE
    -- No markup configured → driver pays the full line price (old behaviour).
    NEW.cost_price := NEW.price;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_fill_order_item_cost ON public.order_items;
CREATE TRIGGER trg_fill_order_item_cost
  BEFORE INSERT ON public.order_items
  FOR EACH ROW EXECUTE FUNCTION public.fill_order_item_cost();

-- 3. Keep orders.restaurant_cost_total in sync with its lines.
CREATE OR REPLACE FUNCTION public.sync_order_cost_total()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_order uuid := COALESCE(NEW.order_id, OLD.order_id);
BEGIN
  UPDATE orders o
  SET restaurant_cost_total = (
        SELECT COALESCE(SUM(oi.cost_price * oi.quantity), 0)
        FROM order_items oi WHERE oi.order_id = v_order)
  WHERE o.id = v_order;
  RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS trg_sync_order_cost_total ON public.order_items;
CREATE TRIGGER trg_sync_order_cost_total
  AFTER INSERT OR UPDATE OF cost_price, quantity OR DELETE ON public.order_items
  FOR EACH ROW EXECUTE FUNCTION public.sync_order_cost_total();

-- 4. pay_restaurant_from_float: debit the restaurant COST, not the customer
--    subtotal. Falls back to the previous formula for orders placed before this
--    migration (no restaurant_cost_total snapshot).
CREATE OR REPLACE FUNCTION public.pay_restaurant_from_float(p_driver_id uuid, p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_snapshot text;
  v_subtotal numeric;
  v_commission numeric;
  v_hbshare  numeric;
  v_cost_total numeric;
  v_pay      numeric;
  v_order_driver uuid;
  v_existing driver_float_transactions%ROWTYPE;
  v_new_float double precision;
BEGIN
  SELECT restaurant_payment_method_snapshot, subtotal,
         COALESCE(commission_amount, 0), COALESCE(hotbite_savings_share, 0),
         restaurant_cost_total, driver_id
    INTO v_snapshot, v_subtotal, v_commission, v_hbshare, v_cost_total, v_order_driver
  FROM orders WHERE id = p_order_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'order % not found', p_order_id;
  END IF;

  -- Only CASH_PAYMENT orders settle the restaurant from the driver's float.
  IF COALESCE(v_snapshot, 'CASH_PAYMENT') <> 'CASH_PAYMENT' THEN
    RETURN jsonb_build_object('deducted', 0, 'method', v_snapshot,
                              'reason', 'bank_payment');
  END IF;

  -- The driver pays the restaurant its REAL COST (customer price minus HotBite's
  -- markup), snapshotted per line as cost_price and summed into
  -- restaurant_cost_total. For legacy orders placed before the cost snapshot
  -- existed, fall back to the old subtotal − commission − member-savings share.
  IF v_cost_total IS NOT NULL THEN
    v_pay := GREATEST(0, v_cost_total);
  ELSE
    v_pay := GREATEST(0,
               COALESCE(v_subtotal, 0)
               - GREATEST(0, COALESCE(v_commission, 0))
               - GREATEST(0, COALESCE(v_hbshare, 0)));
  END IF;

  IF v_pay <= 0 THEN
    RETURN jsonb_build_object('deducted', 0, 'method', v_snapshot,
                              'reason', 'zero_subtotal');
  END IF;

  -- Idempotency: never deduct twice for the same order.
  SELECT * INTO v_existing FROM driver_float_transactions
   WHERE driver_id = p_driver_id AND order_id = p_order_id
     AND type = 'restaurant_payment'
   LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object('deducted', v_existing.amount * -1,
                              'method', v_snapshot,
                              'balance_after', v_existing.balance_after,
                              'idempotent', true);
  END IF;

  v_new_float := apply_driver_float_change(
    p_driver_id, -v_pay, 'restaurant_payment', p_order_id,
    'Cash paid to restaurant for order items (restaurant cost)'
  );

  UPDATE orders SET restaurant_paid_from_float = true WHERE id = p_order_id;

  RETURN jsonb_build_object('deducted', v_pay, 'method', v_snapshot,
                            'commission_withheld', v_commission,
                            'balance_after', v_new_float);
END;
$function$;

NOTIFY pgrst, 'reload schema';
