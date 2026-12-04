-- ─────────────────────────────────────────────────────────────────────────
-- Per-customer "no cash" flag. When set, the customer can't place cash-on-
-- delivery orders — they only see card at checkout, and place-order rejects
-- cash server-side (authoritative). Admin-toggled from the order Options menu.
-- ─────────────────────────────────────────────────────────────────────────

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS cash_disabled boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.admin_set_cash_disabled(
  p_user_id uuid, p_disabled boolean, p_admin_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE v_admin uuid;
BEGIN
  v_admin := public.require_admin(p_admin_id);
  UPDATE users
     SET cash_disabled = p_disabled,
         updated_at    = now()
   WHERE id = p_user_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Customer not found'; END IF;
  RETURN jsonb_build_object('ok', true, 'cash_disabled', p_disabled);
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_set_cash_disabled(uuid, boolean, uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_set_cash_disabled(uuid, boolean, uuid)
  TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
