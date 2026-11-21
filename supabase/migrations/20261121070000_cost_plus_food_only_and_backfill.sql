-- ─────────────────────────────────────────────────────────────────────────
-- Fix + apply cost-plus pricing.
--
-- (a) menus.cost_price is OVERLOADED: grocery uses it for inventory unit cost
--     (margin reporting), while food now uses it as the restaurant cost that
--     drives the customer price. The derive trigger must therefore run for FOOD
--     ONLY — otherwise a grocery inventory-cost update would wrongly rewrite the
--     grocery selling price to cost × 1.03.
--
-- (b) Existing food items had no cost_price, so the +markup never showed. Treat
--     each food item's current (customer) price as its cost and let the trigger
--     bump the customer price by the markup (admin-confirmed: prices go up ~3%).
--     Grocery is untouched.
-- ─────────────────────────────────────────────────────────────────────────

-- (a) Food-only guard on the derive trigger.
CREATE OR REPLACE FUNCTION public.derive_menu_price_from_cost()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_markup numeric;
BEGIN
  -- Grocery cost_price is inventory unit cost, not a food cost-plus base.
  IF COALESCE(NEW.product_type, 'food') = 'grocery' THEN
    RETURN NEW;
  END IF;
  IF NEW.cost_price IS NULL OR NEW.cost_price <= 0 THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(
           r.driver_pay_markup_percent,
           (SELECT value::numeric FROM app_config
             WHERE key = 'driver_pay_markup_percent'),
           0)
    INTO v_markup
  FROM restaurants r WHERE r.id = NEW.restaurant_id;

  NEW.price := round((NEW.cost_price * (1 + COALESCE(v_markup, 0) / 100.0))::numeric, 2);
  RETURN NEW;
END;
$function$;

-- (b) Backfill FOOD items: current price becomes the cost; the trigger then
--     derives the new customer price = cost × (1 + markup%). Skips grocery and
--     anything that already has a cost or a non-positive price.
UPDATE public.menus
SET cost_price = price
WHERE cost_price IS NULL
  AND COALESCE(product_type, 'food') <> 'grocery'
  AND price IS NOT NULL
  AND price > 0;

NOTIFY pgrst, 'reload schema';
