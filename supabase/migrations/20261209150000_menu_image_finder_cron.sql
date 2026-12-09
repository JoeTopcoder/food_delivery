-- ============================================================================
-- Daily AI menu-photo backfill: queues ~50 web-sourced photos per day into the
-- `menu_image_suggestions` review tray by calling the `menu-image-finder` edge
-- function. Admins approve each one in the "AI Menu Photos" screen — nothing
-- goes live automatically (autoApply=false). Runs 09:00 Jamaica (14:00 UTC).
-- Auth: service-role key (same pattern as gen_daily_social_post / FCM cron;
-- the edge function accepts the service-role key as a trusted caller).
-- No-op when the `menu_image_finder_enabled` flag is explicitly turned off.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.queue_daily_menu_photos()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_url text := 'https://yharweliruemjexmuuxn.supabase.co/functions/v1/menu-image-finder';
  v_key text := current_setting('app.settings.service_role_key', true);
BEGIN
  IF COALESCE((SELECT value FROM app_config WHERE key='menu_image_finder_enabled'),'true')
       NOT IN ('true','1') THEN
    RETURN;
  END IF;

  -- Stop spending search quota once the review tray is already backed up.
  IF (SELECT count(*) FROM menu_image_suggestions WHERE status='pending') >= 150 THEN
    RETURN;
  END IF;

  PERFORM net.http_post(
    url     := v_url,
    headers := jsonb_build_object(
                 'Content-Type', 'application/json',
                 'Authorization', 'Bearer ' || COALESCE(v_key, '')),
    body    := jsonb_build_object('limit', 50, 'autoApply', false)
  );
END;
$$;

-- Schedule it (pg_cron). 14:00 UTC daily = 09:00 America/Jamaica.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule('daily_menu_photos') WHERE EXISTS (
      SELECT 1 FROM cron.job WHERE jobname = 'daily_menu_photos');
    PERFORM cron.schedule('daily_menu_photos', '0 14 * * *',
      $cron$ SELECT public.queue_daily_menu_photos() $cron$);
  END IF;
END $$;

notify pgrst, 'reload schema';
