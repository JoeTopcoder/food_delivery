-- Admin-controlled delivery-fee waiver by PERCENT (100% = free, 50% = half
-- off). Generalises the earlier free_delivery flag. Three config keys drive it:
--   delivery_discount_enabled  boolean
--   delivery_discount_percent  0..100
--   delivery_discount_until    ISO timestamp, or '' for no expiry
-- The order edge functions read these and reduce the delivery fee accordingly.
-- Changes are logged by the app_config audit trigger.

-- Seed from the currently-running free-delivery promo (100% until 5pm today).
INSERT INTO app_config (key, value, value_type, category, description) VALUES
  ('delivery_discount_enabled','true','boolean','promotions','Waive delivery fee by percent while active'),
  ('delivery_discount_percent','100','number','promotions','Delivery fee waiver percent (0-100; 100 = free)'),
  ('delivery_discount_until','2026-12-20T22:00:00Z','string','promotions','Delivery discount end time (UTC, ISO). Empty = no expiry')
ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;

-- Retire the old boolean free-delivery keys; superseded by the percent keys.
DELETE FROM app_config WHERE key IN ('free_delivery_enabled','free_delivery_until');

CREATE OR REPLACE FUNCTION public.admin_get_delivery_discount()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT jsonb_build_object(
    'enabled', COALESCE((SELECT value FROM app_config WHERE key='delivery_discount_enabled'),'false') = 'true',
    'percent', COALESCE((SELECT value FROM app_config WHERE key='delivery_discount_percent'),'0')::numeric,
    'until',   COALESCE((SELECT value FROM app_config WHERE key='delivery_discount_until'),'')
  ) INTO v;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_set_delivery_discount(
  p_enabled boolean,
  p_percent numeric,
  p_until   timestamptz DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_pct numeric;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  v_pct := GREATEST(0, LEAST(100, COALESCE(p_percent, 0)));

  UPDATE app_config SET value = CASE WHEN p_enabled THEN 'true' ELSE 'false' END
    WHERE key = 'delivery_discount_enabled';
  UPDATE app_config SET value = trim(to_char(v_pct, 'FM999990.####'))
    WHERE key = 'delivery_discount_percent';
  UPDATE app_config SET value = COALESCE(to_char(p_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '')
    WHERE key = 'delivery_discount_until';

  RETURN admin_get_delivery_discount();
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_delivery_discount() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_set_delivery_discount(boolean, numeric, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_delivery_discount() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_delivery_discount(boolean, numeric, timestamptz) TO authenticated;

NOTIFY pgrst, 'reload schema';
