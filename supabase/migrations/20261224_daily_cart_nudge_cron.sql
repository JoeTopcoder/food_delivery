-- Daily "Your cart's ready for you 🛒" promo push.
--
-- Calls the daily-cart-nudge edge function once each morning. The function
-- itself picks an ACTIVE, PUBLIC promo code at send time (never hardcoded),
-- builds the nudge around it, and pushes to customers with an FCM token.
--
-- 14:22 UTC = 09:22 America/Jamaica (matching the reference notification time).

-- ── Config flags (admin-tunable; no redeploy needed) ────────────────────────
INSERT INTO public.app_config (key, value)
VALUES
  ('daily_cart_nudge_enabled', 'true'),
  -- Audience: 'all' | 'active' | 'inactive'. Default blasts all customers daily;
  -- set 'inactive' to only nudge customers who haven't ordered in 30 days.
  ('daily_cart_nudge_target', 'all')
ON CONFLICT (key) DO NOTHING;
-- (daily_cart_nudge_promo_code is intentionally NOT seeded — leaving it unset
--  means "auto-pick the newest active public code". Set it to pin one code.)

-- ── Schedule ────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule('daily_cart_nudge')
      WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'daily_cart_nudge');

    PERFORM cron.schedule(
      'daily_cart_nudge',
      '22 14 * * *',
      $cron$
      SELECT net.http_post(
        url     := 'https://yharweliruemjexmuuxn.supabase.co/functions/v1/daily-cart-nudge',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'apikey', 'sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52',
          'Authorization', 'Bearer sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52'
        ),
        body    := '{}'::jsonb,
        timeout_milliseconds := 300000
      );
      $cron$
    );
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
