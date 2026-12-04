-- ============================================================================
-- Close the loyalty-code re-entry hole.
--
-- validate-promo bridges a loyalty user_coupon into promo_codes (max_uses=1).
-- When the order is placed, trg_mark_user_coupon_used marks the USER_COUPON used
-- (so auto-apply stops), but the bridged promo_codes mirror's usage_count was
-- never incremented (the app calls increment_promo_usage with the user_coupon's
-- id, which doesn't match the promo_codes row). So the same code could be typed
-- in again and re-validated via validate-promo path 1 → repeated 50% off.
--
-- Fix: when an order carries a promo_code, also RETIRE the single-use (max_uses=1)
-- promo_codes mirror for that code. Multi-use banner promos (max_uses>1 or NULL)
-- are left untouched.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.trg_mark_user_coupon_used()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
BEGIN
  IF NEW.promo_code IS NOT NULL
     AND NEW.user_id IS NOT NULL
     AND length(trim(NEW.promo_code)) > 0
  THEN
    -- The user's single-use coupon record.
    UPDATE public.user_coupons
       SET is_used = true
     WHERE user_id = NEW.user_id
       AND upper(code) = upper(NEW.promo_code)
       AND is_used = false;

    -- Retire the single-use promo_codes mirror so the code can't be re-entered.
    UPDATE public.promo_codes
       SET is_active = false, updated_at = now()
     WHERE upper(code) = upper(NEW.promo_code)
       AND max_uses = 1
       AND is_active = true;
  END IF;
  RETURN NEW;
END;
$function$;

NOTIFY pgrst, 'reload schema';
