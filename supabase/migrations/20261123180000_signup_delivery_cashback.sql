-- ============================================================================
-- New-signup delivery cashback promo: customers who download & sign up from
-- today get 20% of their DELIVERY FEE back in their wallet, on every order
-- delivered during the 4-week campaign window. They pay full price at checkout;
-- the cashback lands in wallets.cashback_balance on delivery. The driver is paid
-- the full delivery share (delivery_fee untouched); the platform funds the
-- cashback. Tunable via app_config.
--
-- Eligible = users.created_at >= promo start (i.e. a NEW signup), AND the order
-- is delivered while the promo is active [start, end].
-- ============================================================================

-- Config (stamp the window once; 4 weeks = 28 days from today)
INSERT INTO public.app_config (key, value, value_type) VALUES
  ('signup_delivery_cashback_enabled', 'true', 'string'),
  ('signup_delivery_cashback_rate',    '0.20', 'string')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

INSERT INTO public.app_config (key, value, value_type) VALUES
  ('signup_delivery_cashback_start', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'string'),
  ('signup_delivery_cashback_end',   to_char((now() + interval '28 days') AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'string')
ON CONFLICT (key) DO NOTHING;  -- don't move the window if re-run

-- Idempotency: one cashback per order (survives a re-delivered order).
CREATE TABLE IF NOT EXISTS public.signup_delivery_cashback_awards (
  order_id   uuid PRIMARY KEY REFERENCES public.orders(id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  amount     numeric NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.signup_delivery_cashback_awards ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS sdc_select_own ON public.signup_delivery_cashback_awards;
CREATE POLICY sdc_select_own ON public.signup_delivery_cashback_awards
  FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_admin());

CREATE OR REPLACE FUNCTION public.award_signup_delivery_cashback()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE
  v_enabled boolean;
  v_rate    numeric;
  v_start   timestamptz;
  v_end     timestamptz;
  v_created timestamptz;
  v_fee     numeric;
  v_cash    numeric;
BEGIN
  IF NEW.status <> 'delivered' OR OLD.status IS NOT DISTINCT FROM 'delivered' THEN
    RETURN NEW;
  END IF;

  v_enabled := COALESCE((SELECT value FROM public.app_config WHERE key='signup_delivery_cashback_enabled'),'false') IN ('true','1');
  IF NOT v_enabled THEN RETURN NEW; END IF;

  -- Already awarded for this order?
  IF EXISTS (SELECT 1 FROM public.signup_delivery_cashback_awards WHERE order_id = NEW.id) THEN
    RETURN NEW;
  END IF;

  v_rate := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='signup_delivery_cashback_rate'), 0.20);
  BEGIN
    v_start := (SELECT value::timestamptz FROM public.app_config WHERE key='signup_delivery_cashback_start');
    v_end   := (SELECT value::timestamptz FROM public.app_config WHERE key='signup_delivery_cashback_end');
  EXCEPTION WHEN others THEN v_start := NULL; v_end := NULL;
  END;

  -- Promo must be active now.
  IF (v_start IS NOT NULL AND now() < v_start) OR (v_end IS NOT NULL AND now() > v_end) THEN
    RETURN NEW;
  END IF;

  -- Customer must be a NEW signup (joined on/after the promo start).
  SELECT created_at INTO v_created FROM public.users WHERE id = NEW.user_id;
  IF v_created IS NULL OR (v_start IS NOT NULL AND v_created < v_start) THEN
    RETURN NEW;
  END IF;

  v_fee := COALESCE(NEW.delivery_fee, 0);
  v_cash := ROUND(v_fee * v_rate, 2);
  IF v_cash <= 0 THEN RETURN NEW; END IF;

  INSERT INTO public.signup_delivery_cashback_awards (order_id, user_id, amount)
  VALUES (NEW.id, NEW.user_id, v_cash)
  ON CONFLICT (order_id) DO NOTHING;
  IF NOT FOUND THEN RETURN NEW; END IF;  -- lost a concurrent race

  INSERT INTO public.wallets (user_id, cashback_balance) VALUES (NEW.user_id, v_cash)
  ON CONFLICT (user_id) DO UPDATE SET
    cashback_balance = public.wallets.cashback_balance + v_cash, updated_at = now();

  INSERT INTO public.wallet_transactions (user_id, amount, type, payment_method, status, order_id, description)
  VALUES (NEW.user_id, v_cash, 'cashback', 'system', 'completed', NEW.id,
    TRIM(TO_CHAR(v_rate * 100, 'FM999990.0##')) || '% delivery cashback (new customer promo) on order #' || UPPER(LEFT(NEW.id::text, 8)));

  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_signup_delivery_cashback ON public.orders;
CREATE TRIGGER trg_signup_delivery_cashback
  AFTER UPDATE OF status ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.award_signup_delivery_cashback();

NOTIFY pgrst, 'reload schema';
