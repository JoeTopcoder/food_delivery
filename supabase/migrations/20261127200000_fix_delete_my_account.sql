-- ============================================================================
-- Fix self-service account deletion. The old delete_my_account() only ran
--   DELETE FROM auth.users WHERE id = auth.uid();
-- but there is NO FK from public.users → auth.users, so the profile row was
-- left behind ("account still there"). A hard delete of public.users is also
-- impossible for any real user: 50 FK constraints (orders, wallet, payments…)
-- are RESTRICT/NO ACTION and block it, and the in-app policy promises
-- transaction records are retained (anonymized) for 7 years.
--
-- Correct behaviour (GDPR-style erasure): scrub all PII on the profile,
-- deactivate it, and destroy the login (auth.users) so the account can never
-- be used again. Financial/order history stays, de-identified.
-- ============================================================================

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS deleted_at timestamptz;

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

  -- 1. Scrub personal data + deactivate the profile (kept for FK integrity and
  --    the 7-year anonymized retention policy).
  UPDATE public.users SET
    name              = 'Deleted User',
    email             = 'deleted+' || v_id::text || '@deleted.hotbite.app',
    phone             = NULL,
    address           = NULL,
    latitude          = NULL,
    longitude         = NULL,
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

  -- 2. Destroy the login identity (cascades to auth sessions/identities/tokens)
  --    so the account can never be signed into again.
  DELETE FROM auth.users WHERE id = v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;

-- The privilege-protection trigger freezes is_active for a normal user JWT,
-- which would revert the deactivation above. Add a narrow carve-out: a user may
-- deactivate THEIR OWN row, but only as part of a soft-delete (deleted_at set).
-- This is self-harm only — no escalation (can't re-activate, change role, or
-- touch another row) — so it's safe.
CREATE OR REPLACE FUNCTION public.protect_user_privilege_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_privileged BOOLEAN :=
       public.is_admin()
    OR auth.role() = 'service_role'
    OR (auth.uid() IS NULL AND auth.role() IS NULL);
BEGIN
  IF v_privileged THEN
    RETURN NEW;
  END IF;

  IF NEW.role IS DISTINCT FROM OLD.role THEN
    RAISE EXCEPTION 'Not allowed to change role'
      USING errcode = 'insufficient_privilege';
  END IF;

  NEW.email_verified := OLD.email_verified;
  NEW.phone_verified := OLD.phone_verified;

  -- Allow a user to deactivate their own account during self-deletion.
  IF NOT (NEW.is_active = false
          AND NEW.deleted_at IS NOT NULL
          AND auth.uid() = NEW.id) THEN
    NEW.is_active := OLD.is_active;
  END IF;

  RETURN NEW;
END;
$function$;

NOTIFY pgrst, 'reload schema';
