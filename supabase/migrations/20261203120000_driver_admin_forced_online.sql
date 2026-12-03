-- ============================================================================
-- Admin-forced driver online state + reconcile fix.
--
-- Context: migration 20261120010000 added a heartbeat model — the driver app
-- pings `last_seen` while online, and reconcile_stale_drivers_offline() flips a
-- driver offline once their heartbeat goes stale (default 5 min). "Online riders"
-- counts is_online = true.
--
-- Two problems this fixes:
--  1) An admin turning a driver ON could not stick — the next reconcile flipped
--     them back offline within 5 min because the driver's app wasn't heartbeating.
--     New column `online_forced_by_admin` exempts admin-forced drivers from the
--     staleness reconcile, so they stay online until an admin (or the driver's
--     own app) turns them off.
--  2) The reconcile only touched rows WHERE is_online = true, so a driver left in
--     the half-online state is_available = true / is_online = false (legacy drift)
--     never got cleaned and never counted. The reconcile now also clears a stale
--     is_available.
-- ============================================================================

BEGIN;

ALTER TABLE public.drivers
  ADD COLUMN IF NOT EXISTS online_forced_by_admin boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.reconcile_stale_drivers_offline()
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_mins numeric; v_cnt int;
BEGIN
  SELECT COALESCE((SELECT NULLIF(value,'')::numeric FROM public.app_config WHERE key='driver_online_stale_minutes'), 5)
    INTO v_mins;
  -- Flip any driver who still reads online/available offline once their heartbeat
  -- is stale -- EXCEPT drivers an admin explicitly forced online.
  UPDATE public.drivers
     SET is_online = false, is_available = false, updated_at = now()
   WHERE (is_online = true OR is_available = true)
     AND online_forced_by_admin = false
     AND (last_seen IS NULL OR last_seen < now() - make_interval(mins => v_mins::int));
  GET DIAGNOSTICS v_cnt = ROW_COUNT;
  RETURN v_cnt;
END;
$$;

REVOKE ALL ON FUNCTION public.reconcile_stale_drivers_offline() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reconcile_stale_drivers_offline() TO authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
