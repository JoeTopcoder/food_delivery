-- admin_create_promo gains an optional target customer (by email). When given,
-- the code is assigned to that customer only (promo_codes.target_user_id), which
-- validate-promo enforces. Email resolved server-side under require_admin.
CREATE OR REPLACE FUNCTION public.admin_create_promo(
  p_code text, p_discount_type text, p_discount_value numeric,
  p_min_order_amount numeric DEFAULT NULL::numeric,
  p_max_uses integer DEFAULT NULL::integer,
  p_expires_at timestamp with time zone DEFAULT NULL::timestamp with time zone,
  p_target_user_email text DEFAULT NULL::text)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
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

  IF p_target_user_email IS NOT NULL AND trim(p_target_user_email) <> '' THEN
    SELECT id INTO v_target FROM public.users
    WHERE lower(email) = lower(trim(p_target_user_email)) LIMIT 1;
    IF v_target IS NULL THEN
      RAISE EXCEPTION 'No customer found with email %', p_target_user_email;
    END IF;
  END IF;

  INSERT INTO promo_codes (code, discount_type, discount_value,
    min_order_amount, max_uses, expires_at, is_active, target_user_id)
  VALUES (upper(trim(p_code)), p_discount_type, p_discount_value,
    p_min_order_amount, p_max_uses, p_expires_at, true, v_target)
  RETURNING id INTO v_id;
  RETURN v_id;
END; $function$;

NOTIFY pgrst, 'reload schema';
