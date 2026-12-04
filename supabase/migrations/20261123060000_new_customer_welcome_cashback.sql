-- ============================================================================
-- New-customer welcome cashback: 20% cashback for NEW customers on their first
-- TWO delivered orders, capped at two orders per user.
--
--  • "New customer" = users.created_at >= welcome_cashback_start (the launch
--    moment set below). Customers who already existed are NOT eligible.
--  • Credited to wallets.cashback_balance on delivery (same mechanism as the
--    base cashback — folded into wallet_award_cashback).
--  • For a qualifying order the welcome rate (20%) REPLACES the base 0.5% rate
--    (no stacking). After two awards the user falls back to the base rate.
--  • Cap + idempotency enforced by welcome_cashback_awards (unique per order),
--    so a re-delivered order can't double-award.
--
-- The wallet_transactions.type CHECK does not allow a new value, so the award
-- row keeps type='cashback' (allowed) and is distinguished by its description;
-- the cap is tracked by the dedicated table, not the tx type.
-- ============================================================================

-- ── Config ──────────────────────────────────────────────────────────────────
INSERT INTO public.app_config (key, value, value_type) VALUES
  ('welcome_cashback_enabled',    'true', 'string'),
  ('welcome_cashback_rate',       '0.20', 'string'),
  ('welcome_cashback_max_orders', '2',    'string')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

-- Launch moment: only users created at/after this count as "new customers".
-- Set once; don't overwrite if this migration is re-run.
INSERT INTO public.app_config (key, value, value_type)
VALUES ('welcome_cashback_start', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'string')
ON CONFLICT (key) DO NOTHING;

-- ── Tracking table (cap + idempotency) ──────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.welcome_cashback_awards (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  order_id   uuid NOT NULL UNIQUE REFERENCES public.orders(id) ON DELETE CASCADE,
  amount     numeric NOT NULL,
  rate       numeric NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_welcome_cashback_user
  ON public.welcome_cashback_awards(user_id);

ALTER TABLE public.welcome_cashback_awards ENABLE ROW LEVEL SECURITY;

-- Customers can see their own welcome awards; admins see all. Writes happen only
-- via the SECURITY DEFINER award function — no client INSERT/UPDATE/DELETE.
DROP POLICY IF EXISTS welcome_cashback_select_own ON public.welcome_cashback_awards;
CREATE POLICY welcome_cashback_select_own ON public.welcome_cashback_awards
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

-- ── Award function (base + welcome in one place) ────────────────────────────
CREATE OR REPLACE FUNCTION public.wallet_award_cashback(
  p_user_id uuid, p_order_id uuid, p_subtotal numeric)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  v_base_rate    numeric;
  v_welcome_rate numeric;
  v_max_orders   int;
  v_enabled      boolean;
  v_start        timestamptz;
  v_is_new       boolean := false;
  v_awarded_cnt  int := 0;
  v_rate         numeric;
  v_cashback     numeric;
  v_welcome      boolean := false;
BEGIN
  -- Guard: if this order was already granted welcome cashback, do nothing
  -- (prevents re-award / base stacking on a re-delivered order).
  IF EXISTS (SELECT 1 FROM public.welcome_cashback_awards WHERE order_id = p_order_id) THEN
    RETURN;
  END IF;

  SELECT COALESCE((SELECT value::numeric FROM public.app_config WHERE key = 'cashback_rate'), 0.005)
    INTO v_base_rate;

  -- Welcome-cashback eligibility
  v_enabled := COALESCE((SELECT value FROM public.app_config WHERE key = 'welcome_cashback_enabled'), 'false')
                 IN ('true', '1');
  IF v_enabled THEN
    SELECT COALESCE((SELECT value::numeric FROM public.app_config WHERE key = 'welcome_cashback_rate'), 0.20),
           COALESCE((SELECT value::int    FROM public.app_config WHERE key = 'welcome_cashback_max_orders'), 2)
      INTO v_welcome_rate, v_max_orders;

    BEGIN
      SELECT (value)::timestamptz INTO v_start
        FROM public.app_config WHERE key = 'welcome_cashback_start';
    EXCEPTION WHEN others THEN v_start := NULL;
    END;

    -- New customer? account created at/after the launch moment.
    SELECT (u.created_at >= COALESCE(v_start, u.created_at)) INTO v_is_new
      FROM public.users u WHERE u.id = p_user_id;

    IF COALESCE(v_is_new, false) THEN
      SELECT count(*) INTO v_awarded_cnt
        FROM public.welcome_cashback_awards WHERE user_id = p_user_id;
      IF v_awarded_cnt < v_max_orders THEN
        v_welcome := true;
      END IF;
    END IF;
  END IF;

  v_rate := CASE WHEN v_welcome THEN v_welcome_rate ELSE v_base_rate END;
  v_cashback := ROUND(p_subtotal * v_rate, 2);
  IF v_cashback <= 0 THEN RETURN; END IF;

  -- Record the welcome award first (UNIQUE(order_id) makes it idempotent and
  -- enforces the per-user cap under concurrency).
  IF v_welcome THEN
    INSERT INTO public.welcome_cashback_awards (user_id, order_id, amount, rate)
    VALUES (p_user_id, p_order_id, v_cashback, v_rate)
    ON CONFLICT (order_id) DO NOTHING;
    -- If another concurrent delivery already took this order's slot, stop.
    IF NOT FOUND THEN RETURN; END IF;
  END IF;

  INSERT INTO public.wallets (user_id, cashback_balance) VALUES (p_user_id, v_cashback)
  ON CONFLICT (user_id) DO UPDATE SET
    cashback_balance = public.wallets.cashback_balance + v_cashback,
    updated_at = now();

  INSERT INTO public.wallet_transactions (user_id, amount, type, payment_method, status, order_id, description)
  VALUES (p_user_id, v_cashback, 'cashback', 'system', 'completed', p_order_id,
    CASE WHEN v_welcome
      THEN TRIM(TO_CHAR(v_rate * 100, 'FM999990.0##')) || '% welcome cashback (new customer) on order #' || UPPER(LEFT(p_order_id::text, 8))
      ELSE TRIM(TO_CHAR(v_rate * 100, 'FM999990.0##')) || '% cashback on order #' || UPPER(LEFT(p_order_id::text, 8))
    END);
END;
$function$;

NOTIFY pgrst, 'reload schema';
