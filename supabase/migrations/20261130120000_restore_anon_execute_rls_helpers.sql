-- ============================================================================
-- Restore anon EXECUTE on the SECURITY DEFINER helpers that RLS policies call.
--
-- BUG: migration 20261... (advisor 0028, commit 0152c59) revoked anon EXECUTE on
-- 116 privileged SECURITY DEFINER RPCs. Five of those are NOT called by the app
-- directly -- they are referenced inside RLS policy expressions that apply to
-- PUBLIC / anon. When a guest (anon) reads such a table, Postgres evaluates the
-- policy, tries to call the helper, and fails with:
--     42501: permission denied for function <helper>
--
-- Symptom: a signed-out guest tapping "See All Restaurants" (and other guest
-- browsing: menus, group orders, rides) got "You don't have permission to do
-- that." The restaurants table's public_read policy calls current_user_is_admin().
--
-- FIX: a function used inside an anon-facing RLS policy MUST be executable by
-- anon. All five are SECURITY DEFINER boolean/id helpers that return false/NULL
-- for a guest, so exposing EXECUTE leaks nothing. This restores exactly the five
-- the revoke should have skipped; the other 111 stay revoked.
-- ============================================================================

BEGIN;

GRANT EXECUTE ON FUNCTION public.current_user_is_admin()                TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin()                            TO anon;
GRANT EXECUTE ON FUNCTION public.current_user_owns_restaurant(uuid)     TO anon;
GRANT EXECUTE ON FUNCTION public.auth_is_group_host(uuid)              TO anon;
GRANT EXECUTE ON FUNCTION public.ride_customer_id(uuid)                TO anon;

NOTIFY pgrst, 'reload schema';

COMMIT;
