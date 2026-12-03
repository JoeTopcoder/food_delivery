-- Keep analytics live: recompute today's daily_metrics every minute so the
-- admin Analytics charts (DAU trend / top restaurants, which read the
-- daily_metrics aggregate) stay up to date without a manual refresh. Fixes the
-- lag for the already-shipped app too (it re-reads daily_metrics on its poll).
SELECT cron.unschedule('analytics_refresh_today') WHERE EXISTS
  (SELECT 1 FROM cron.job WHERE jobname = 'analytics_refresh_today');
SELECT cron.schedule('analytics_refresh_today', '* * * * *',
  $cron$ SELECT public.refresh_daily_metrics((now() AT TIME ZONE 'America/Jamaica')::date); $cron$);
