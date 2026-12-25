-- Lock down daily-cart-nudge. The function runs verify_jwt=false (so pg_cron can
-- reach it), which otherwise leaves it callable by anyone with the public anon
-- key. The function now requires EITHER an admin JWT (the admin "Send now"
-- button) OR a secret cron key. Here we mint that key and have the cron send it.

-- Mint the shared secret once (kept only in app_config + the cron header; both
-- live inside the trusted database).
INSERT INTO public.app_config (key, value)
VALUES ('cart_nudge_cron_key', gen_random_uuid()::text)
ON CONFLICT (key) DO NOTHING;

-- Reschedule the daily cron to pass the secret in the x-cron-key header.
DO $$
DECLARE
  k text;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    SELECT value INTO k FROM public.app_config WHERE key = 'cart_nudge_cron_key';

    PERFORM cron.unschedule('daily_cart_nudge')
      WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'daily_cart_nudge');

    PERFORM cron.schedule(
      'daily_cart_nudge',
      '22 14 * * *',
      format(
        $cron$
        SELECT net.http_post(
          url     := 'https://yharweliruemjexmuuxn.supabase.co/functions/v1/daily-cart-nudge',
          headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'apikey', 'sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52',
            'Authorization', 'Bearer sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52',
            'x-cron-key', %L
          ),
          body    := '{}'::jsonb,
          timeout_milliseconds := 300000
        );
        $cron$, k)
    );
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
