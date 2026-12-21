-- Daily refresh of every user's Stripe Radar risk level (shown beside names in
-- admin User Management). Calls the sync-stripe-risk edge function once each
-- morning so admins don't have to tap "Sync Stripe risk" manually.
--
-- Runs 10:15 UTC (05:15 America/Jamaica). The whole-base backfill path returns
-- only a count and no user data, so the publishable key is enough to clear the
-- gateway; the function uses its own service role to read Stripe and write
-- users.stripe_risk_level.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule('stripe_risk_daily')
      WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'stripe_risk_daily');

    PERFORM cron.schedule(
      'stripe_risk_daily',
      '15 10 * * *',
      $cron$
      SELECT net.http_post(
        url     := 'https://yharweliruemjexmuuxn.supabase.co/functions/v1/sync-stripe-risk',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'apikey', 'sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52',
          'Authorization', 'Bearer sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52'
        ),
        body    := '{"all": true}'::jsonb,
        timeout_milliseconds := 300000
      );
      $cron$
    );
  END IF;
END $$;
