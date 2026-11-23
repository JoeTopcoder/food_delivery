-- ============================================================================
-- LOYALTY PUNCH-CARD — fix the money leak.
--
-- Bugs:
--   1. The streak ticked on order INSERT (placed), so a customer could inflate
--      the card by placing orders they never complete. It must count only when
--      an order is marked DELIVERED.
--   2. Each completed cycle minted a new 50% coupon even if the customer still
--      had an unused one — rewards STACKED (e.g. 3 unused), so they got 50% off
--      order after order. A customer must have at most ONE pending reward, and
--      the code works exactly once.
--
-- Fix: tick on the delivered transition (once per order), and issue a reward on
-- a completed cycle ONLY when no unused loyalty coupon already exists.
-- Also backfill: revoke all but the newest unused loyalty coupon per customer.
-- ============================================================================
BEGIN;

CREATE OR REPLACE FUNCTION public.order_loyalty_tick()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_enabled  boolean;
  v_size     integer;
  v_discount integer;
  v_count    integer;
  v_code     text;
BEGIN
  -- Count ONLY a real, single-restaurant customer order on its transition to
  -- delivered (never on placement, never re-counting a row already delivered).
  IF NEW.status <> 'delivered'
     OR OLD.status IS NOT DISTINCT FROM NEW.status
     OR OLD.status = 'delivered'
     OR NEW.user_id IS NULL
     OR NEW.order_group_id IS NOT NULL THEN
    RETURN NEW;
  END IF;

  v_enabled := COALESCE((SELECT value FROM app_config WHERE key='loyalty_streak_enabled'),'true') = 'true';
  IF NOT v_enabled THEN RETURN NEW; END IF;

  v_size     := COALESCE((SELECT value::int FROM app_config WHERE key='loyalty_streak_size'), 6);
  v_discount := COALESCE((SELECT value::int FROM app_config WHERE key='loyalty_streak_discount'), 50);
  IF v_size < 1 THEN v_size := 6; END IF;

  INSERT INTO public.order_loyalty_streaks (user_id, order_count)
  VALUES (NEW.user_id, 1)
  ON CONFLICT (user_id) DO UPDATE
    SET order_count = public.order_loyalty_streaks.order_count + 1,
        updated_at  = now()
  RETURNING order_count INTO v_count;

  -- Completed a full cycle on THIS delivery?
  IF v_count % v_size = 0 THEN
    -- No stacking: issue a reward only if the customer has no unused loyalty
    -- coupon already. Guarantees at most one pending 50% code at a time.
    IF NOT EXISTS (
      SELECT 1 FROM public.user_coupons
      WHERE user_id = NEW.user_id AND is_used = false AND expires_at > now()
        AND reason ILIKE '%Loyalty reward%'
    ) THEN
      v_code := 'LOYAL' || v_discount || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
      INSERT INTO public.user_coupons
        (user_id, code, discount_percent, discount_amount, min_order, reason, is_used, expires_at, created_at)
      VALUES
        (NEW.user_id, v_code, v_discount, 0, 0,
         '🎉 Loyalty reward — ' || v_discount || '% off your next order!',
         false, now() + interval '30 days', now());

      UPDATE public.order_loyalty_streaks
         SET rewards_issued = rewards_issued + 1, updated_at = now()
       WHERE user_id = NEW.user_id;
    END IF;
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;  -- never block the order on a loyalty error
END;
$$;

-- Re-point the trigger: delivered transition, not INSERT.
DROP TRIGGER IF EXISTS trg_order_loyalty_tick ON public.orders;
CREATE TRIGGER trg_order_loyalty_tick
  AFTER UPDATE OF status ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.order_loyalty_tick();

-- ── Backfill: stop the existing stacked rewards from paying out repeatedly.
-- Keep only the NEWEST unused loyalty coupon per customer; revoke the rest.
WITH ranked AS (
  SELECT id, row_number() OVER (PARTITION BY user_id ORDER BY created_at DESC) AS rn
  FROM public.user_coupons
  WHERE reason ILIKE '%Loyalty reward%' AND is_used = false AND expires_at > now()
)
UPDATE public.user_coupons SET is_used = true
WHERE id IN (SELECT id FROM ranked WHERE rn > 1);

COMMIT;

NOTIFY pgrst, 'reload schema';
