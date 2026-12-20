-- Allow admins to edit an existing promo code. Full-form update: every field is
-- passed, so NULLs legitimately clear min order / max uses / expiry / per-user
-- limit. Target customer is NOT edited here (kept as-is). SECURITY DEFINER +
-- require_admin, matching admin_create_promo.
DROP FUNCTION IF EXISTS public.admin_update_promo(
  uuid, text, text, numeric, numeric, integer, timestamptz, integer, text
);

CREATE FUNCTION public.admin_update_promo(
  p_promo_id uuid,
  p_code text,
  p_discount_type text,
  p_discount_value numeric,
  p_min_order_amount numeric DEFAULT NULL,
  p_max_uses integer DEFAULT NULL,
  p_expires_at timestamptz DEFAULT NULL,
  p_per_user_limit integer DEFAULT NULL,
  p_applies_to text DEFAULT 'subtotal'
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE v_applies text;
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
  v_applies := lower(coalesce(trim(p_applies_to), 'subtotal'));
  IF v_applies NOT IN ('subtotal','delivery_fee','total') THEN
    RAISE EXCEPTION 'Invalid applies_to: %', p_applies_to;
  END IF;

  UPDATE promo_codes SET
    code            = upper(trim(p_code)),
    discount_type   = p_discount_type,
    discount_value  = p_discount_value,
    min_order_amount= p_min_order_amount,
    max_uses        = p_max_uses,
    expires_at      = p_expires_at,
    per_user_limit  = p_per_user_limit,
    applies_to      = v_applies,
    updated_at      = now()
  WHERE id = p_promo_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Promo not found: %', p_promo_id;
  END IF;
END; $function$;

REVOKE ALL ON FUNCTION public.admin_update_promo(
  uuid, text, text, numeric, numeric, integer, timestamptz, integer, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_promo(
  uuid, text, text, numeric, numeric, integer, timestamptz, integer, text
) TO authenticated;

NOTIFY pgrst, 'reload schema';
