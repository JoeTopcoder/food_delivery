-- ─────────────────────────────────────────────────────────────────────────
-- Cost-plus pricing: the menu COST is the source of truth; the customer price
-- is the cost PLUS the markup %.
--
-- Direction (admin confirmed): restaurant cost $1200, markup 3% →
--   driver pays the restaurant   = $1200  (menus.cost_price)
--   customer is charged          = 1200 × 1.03 = $1236  (menus.price)
--   HotBite margin               = $36
--
-- So whenever menus.cost_price is set, menus.price is DERIVED = cost × (1+mk).
-- The whole app keeps reading menus.price as the customer price (no checkout
-- rework); the driver-pay path already uses cost_price (see
-- [[project_driver_pay_restaurant_cost]]). Items with no cost_price keep their
-- manually-set customer price (back-compat).
--
-- Markup resolution: restaurants.driver_pay_markup_percent → app_config
-- 'driver_pay_markup_percent' (default 3) → 0.
-- ─────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.derive_menu_price_from_cost()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_markup numeric;
BEGIN
  IF NEW.cost_price IS NULL OR NEW.cost_price <= 0 THEN
    RETURN NEW;  -- no cost entered → leave the manual customer price alone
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

DROP TRIGGER IF EXISTS trg_derive_menu_price_from_cost ON public.menus;
CREATE TRIGGER trg_derive_menu_price_from_cost
  BEFORE INSERT OR UPDATE OF cost_price ON public.menus
  FOR EACH ROW EXECUTE FUNCTION public.derive_menu_price_from_cost();

NOTIFY pgrst, 'reload schema';
