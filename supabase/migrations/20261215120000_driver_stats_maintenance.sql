-- Maintain drivers.rating and drivers.completed_deliveries from real data.
-- These columns were never kept up to date (always 0/null), so the admin driver
-- cards and the driver's own profile showed 0.0 / 0 trips even for active
-- drivers. Here we: (1) add a recompute function, (2) backfill every driver,
-- (3) keep them current via triggers on orders (delivered count) and reviews
-- (average rating).

CREATE OR REPLACE FUNCTION public.recompute_driver_stats(p_driver_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- drivers has a protect_driver_score_fields trigger that pins rating and
  -- completed_deliveries unless this GUC is set (the trusted compute path).
  PERFORM set_config('hotbite.priority_write', 'on', true);
  UPDATE public.drivers d
  SET
    completed_deliveries = (
      SELECT COUNT(*) FROM public.orders o
      WHERE o.driver_id = d.id AND o.status = 'delivered'
    ),
    rating = (
      SELECT ROUND(AVG(r.rating)::numeric, 2)
      FROM public.reviews r
      WHERE r.driver_id = d.id AND r.rating IS NOT NULL
    )
  WHERE d.id = p_driver_id;
END;
$$;

-- Backfill all drivers now. Must go through recompute_driver_stats (not a bare
-- UPDATE) because drivers.protect_driver_score_fields pins these columns unless
-- the hotbite.priority_write GUC is set, which the function does.
DO $backfill$
DECLARE r RECORD;
BEGIN
  FOR r IN SELECT id FROM public.drivers LOOP
    PERFORM public.recompute_driver_stats(r.id);
  END LOOP;
END $backfill$;

-- ── Trigger: orders → delivered count ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.trg_order_driver_stats()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.driver_id IS NOT NULL THEN
    PERFORM public.recompute_driver_stats(NEW.driver_id);
  END IF;
  -- If the driver changed on an order, refresh the old driver too.
  IF TG_OP = 'UPDATE' AND OLD.driver_id IS NOT NULL
     AND OLD.driver_id IS DISTINCT FROM NEW.driver_id THEN
    PERFORM public.recompute_driver_stats(OLD.driver_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS order_driver_stats ON public.orders;
CREATE TRIGGER order_driver_stats
AFTER INSERT OR UPDATE OF status, driver_id ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.trg_order_driver_stats();

-- ── Trigger: reviews → average rating ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.trg_review_driver_stats()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.driver_id IS NOT NULL THEN
      PERFORM public.recompute_driver_stats(OLD.driver_id);
    END IF;
    RETURN OLD;
  END IF;
  IF NEW.driver_id IS NOT NULL THEN
    PERFORM public.recompute_driver_stats(NEW.driver_id);
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.driver_id IS NOT NULL
     AND OLD.driver_id IS DISTINCT FROM NEW.driver_id THEN
    PERFORM public.recompute_driver_stats(OLD.driver_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS review_driver_stats ON public.reviews;
CREATE TRIGGER review_driver_stats
AFTER INSERT OR UPDATE OF rating, driver_id OR DELETE ON public.reviews
FOR EACH ROW
EXECUTE FUNCTION public.trg_review_driver_stats();

NOTIFY pgrst, 'reload schema';
