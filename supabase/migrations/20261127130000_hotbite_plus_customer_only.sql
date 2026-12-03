-- ============================================================================
-- HotBite+ membership is for CUSTOMERS only — never admins, drivers,
-- restaurants, service providers or hosts.
--
-- Memberships are created through more than one path (the activate_membership
-- RPC used by one-off/NCB payment flows and admin, AND direct service-role
-- INSERTs from the Stripe subscription edge functions). The only chokepoint
-- that covers them all is the table itself, so enforce with a trigger.
--
-- Allowed roles: 'customer' and legacy 'user'. Any other role is rejected.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.enforce_membership_customer_only()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_role text;
BEGIN
  SELECT role INTO v_role FROM public.users WHERE id = NEW.user_id;
  IF v_role IS NOT NULL AND v_role NOT IN ('customer', 'user') THEN
    RAISE EXCEPTION 'HotBite+ membership is for customers only (account role: %)', v_role
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS membership_customer_only ON public.customer_memberships;
CREATE TRIGGER membership_customer_only
  BEFORE INSERT OR UPDATE ON public.customer_memberships
  FOR EACH ROW EXECUTE FUNCTION public.enforce_membership_customer_only();

NOTIFY pgrst, 'reload schema';
