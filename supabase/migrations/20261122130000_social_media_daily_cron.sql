-- ============================================================================
-- Daily auto-draft: the Social Media Manager generates one post every morning
-- (08:00 Jamaica = 13:00 UTC) by calling ai-banner-designer (mode=social_post).
-- Admins review/download it in the Social Media screen. No-op when the feature
-- flag is off. Auth: service-role key (same pattern as the FCM push cron).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.gen_daily_social_post()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_url text := 'https://yharweliruemjexmuuxn.supabase.co/functions/v1/ai-banner-designer';
  v_key text := current_setting('app.settings.service_role_key', true);
BEGIN
  IF COALESCE((SELECT value FROM app_config WHERE key='social_media_manager_enabled'),'true')
       NOT IN ('true','1') THEN
    RETURN;
  END IF;
  -- Skip if a post was already drafted today (idempotent against retries).
  IF EXISTS (SELECT 1 FROM social_posts
             WHERE for_date = (now() AT TIME ZONE 'America/Jamaica')::date
               AND created_by = 'ai') THEN
    RETURN;
  END IF;

  PERFORM net.http_post(
    url     := v_url,
    headers := jsonb_build_object(
                 'Content-Type', 'application/json',
                 'Authorization', 'Bearer ' || COALESCE(v_key, '')),
    body    := jsonb_build_object('mode','social_post','platform','all')
  );
END;
$$;

-- Schedule it (pg_cron). 13:00 UTC daily.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule('daily_social_post') WHERE EXISTS (
      SELECT 1 FROM cron.job WHERE jobname = 'daily_social_post');
    PERFORM cron.schedule('daily_social_post', '0 13 * * *',
      $cron$ SELECT public.gen_daily_social_post() $cron$);
  END IF;
END $$;
