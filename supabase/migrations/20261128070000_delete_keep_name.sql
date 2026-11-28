-- Keep the customer's NAME when they delete their account (so order history /
-- admin still shows who it was), instead of overwriting it to "Deleted User".
-- Everything else is still scrubbed (email/phone/address/coords/birthday/photo/
-- push tokens), the account is deactivated, and the login is destroyed.
CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE v_id uuid := auth.uid();
BEGIN
  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  UPDATE public.users SET
    -- name is intentionally KEPT
    email             = 'deleted+' || v_id::text || '@deleted.hotbite.app',
    phone             = NULL,
    address           = NULL,
    latitude          = NULL,
    longitude          = NULL,
    birthday          = NULL,
    profile_image_url = NULL,
    fcm_token         = NULL,
    voip_token        = NULL,
    is_active         = false,
    blocked_at        = now(),
    blocked_reason    = 'account_deleted',
    deleted_at        = now(),
    updated_at        = now()
  WHERE id = v_id;

  DELETE FROM auth.users WHERE id = v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;

NOTIFY pgrst, 'reload schema';
