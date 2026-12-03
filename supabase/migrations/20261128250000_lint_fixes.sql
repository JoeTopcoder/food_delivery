-- ============================================================================
-- Database linter fixes (Supabase advisors) for functions added/touched this
-- session. Two concrete classes:
--
-- 1) function_search_path_mutable (lint 0011): SECURITY DEFINER / trigger /
--    default-expression functions must pin search_path so a malicious object in
--    another schema on the caller's search_path can't be resolved instead.
--    CONVENTION going forward: every new function gets
--    `SET search_path = public, pg_temp` (or TO 'public','pg_temp').
--
-- 2) *_security_definer_function_executable (lints 0028/0029): INTERNAL helper
--    functions that only other SECURITY DEFINER functions call should not be
--    directly executable by anon/authenticated. pharmacy_audit and pharmacy_flag
--    are internal-only (the Flutter client reads app_config directly and never
--    calls them), so revoke client EXECUTE. Other pharmacy_* RPCs are MEANT to
--    be called by signed-in users and self-authorize via auth.uid() /
--    is_verified_pharmacist() — those advisor warnings are expected and correct
--    for this app's RPC pattern, so they are intentionally left as-is.
-- ============================================================================

-- 1) Pin search_path on the flagged functions, whatever their signatures.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'lock_cancelled_order_status',
        'pharmacy_next_rx_ref',
        'pharmacy_next_order_ref',
        'point_in_jsonb_polygon',
        'point_in_region',
        'active_region_ids_for_point'
      )
  LOOP
    EXECUTE format('ALTER FUNCTION %s SET search_path = public, pg_temp', r.sig);
  END LOOP;
END $$;

-- 2) Lock down internal-only pharmacy helpers (never called by the client).
--    Other SECURITY DEFINER functions call them as the owner, so this is safe.
REVOKE EXECUTE ON FUNCTION public.pharmacy_audit(text,text,uuid,uuid,text,text,jsonb) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.pharmacy_flag(text) FROM authenticated;

NOTIFY pgrst, 'reload schema';
