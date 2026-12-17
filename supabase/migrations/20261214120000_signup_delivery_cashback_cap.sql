-- Cap the signup DELIVERY cashback (20% of delivery fee for new signups) to a
-- maximum number of orders per customer, so it no longer pays out on EVERY
-- order for the whole promo window. Default cap = 2 (matches the welcome
-- cashback's first-2-orders behaviour). Configurable via app_config.

INSERT INTO public.app_config (key, value, value_type, category, description, updated_at)
VALUES ('signup_delivery_cashback_max_orders', '2', 'int', 'promo',
        'Max number of orders per customer that earn the 20% signup delivery cashback.', now())
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.award_signup_delivery_cashback()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_enabled boolean;
  v_rate    numeric;
  v_start   timestamptz;
  v_end     timestamptz;
  v_created timestamptz;
  v_fee     numeric;
  v_cash    numeric;
  v_max     int;
  v_cnt     int;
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
  v_max  := COALESCE((SELECT value::int FROM public.app_config WHERE key='signup_delivery_cashback_max_orders'), 2);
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

  -- Per-customer cap: stop once they have already earned it v_max times.
  SELECT count(*) INTO v_cnt FROM public.signup_delivery_cashback_awards WHERE user_id = NEW.user_id;
  IF v_cnt >= v_max THEN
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
END $function$;

NOTIFY pgrst, 'reload schema';
