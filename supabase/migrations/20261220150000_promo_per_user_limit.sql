-- Per-user usage limit on promo codes: how many times EACH customer may redeem
-- a code (distinct from max_uses, the global cap). NULL = unlimited per user.
ALTER TABLE public.promo_codes
  ADD COLUMN IF NOT EXISTS per_user_limit integer;

-- Replace admin_create_promo with an 8th param. We DROP + CREATE (rather than a
-- second overload) so PostgREST never has two candidates to choose between —
-- the ambiguity that broke promo creation before (PGRST203).
DROP FUNCTION IF EXISTS public.admin_create_promo(
  text, text, numeric, numeric, integer, timestamptz, text
);

CREATE FUNCTION public.admin_create_promo(
  p_code text,
  p_discount_type text,
  p_discount_value numeric,
  p_min_order_amount numeric DEFAULT NULL,
  p_max_uses integer DEFAULT NULL,
  p_expires_at timestamptz DEFAULT NULL,
  p_target_user_email text DEFAULT NULL,
  p_per_user_limit integer DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE v_id uuid; v_target uuid;
BEGIN
  PERFORM public.require_admin(auth.uid());
  IF p_discount_type NOT IN ('percentage','fixed') THEN
    RAISE EXCEPTION 'Invalid discount type: %', p_discount_type;
  END IF;
  IF COALESCE(p_discount_value,0) <= 0 THEN
    RAISE EXCEPTION 'Discount value must be positive';
  END IF;
  IF p_per_user_limit IS NOT NULL AND p_per_user_limit <= 0 THEN
    RAISE EXCEPTION 'Per-user limit must be a positive number';
  END IF;

  IF p_target_user_email IS NOT NULL AND trim(p_target_user_email) <> '' THEN
    SELECT id INTO v_target FROM public.users
    WHERE lower(email) = lower(trim(p_target_user_email)) LIMIT 1;
    IF v_target IS NULL THEN
      RAISE EXCEPTION 'No customer found with email %', p_target_user_email;
    END IF;
  END IF;

  INSERT INTO promo_codes (code, discount_type, discount_value,
    min_order_amount, max_uses, expires_at, is_active, target_user_id,
    per_user_limit)
  VALUES (upper(trim(p_code)), p_discount_type, p_discount_value,
    p_min_order_amount, p_max_uses, p_expires_at, true, v_target,
    p_per_user_limit)
  RETURNING id INTO v_id;
  RETURN v_id;
END; $function$;

REVOKE ALL ON FUNCTION public.admin_create_promo(
  text, text, numeric, numeric, integer, timestamptz, text, integer
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_create_promo(
  text, text, numeric, numeric, integer, timestamptz, text, integer
) TO authenticated;

NOTIFY pgrst, 'reload schema';
