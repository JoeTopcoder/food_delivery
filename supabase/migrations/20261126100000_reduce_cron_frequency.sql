-- Reduce high-frequency cron jobs to cut recurring CPU / connection churn on a
-- low-traffic Nano. These ran every 1–3 minutes regardless of volume; several
-- are for lightly-used features (call fallback, pickup telephony, dineout, ride
-- expiry). Slowing them trims the periodic CPU spikes with negligible UX impact.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES
    ('call_fallback_reconcile',  '*/5 * * * *'),
    ('expire-ride-requests',     '*/3 * * * *'),
    ('pickup-ready-jobs',        '*/3 * * * *'),
    ('remind-stores-mark-ready', '*/5 * * * *'),
    ('dineout-release-holds',    '*/5 * * * *'),
    ('pickup-dial',              '*/5 * * * *'),
    ('pickup-scan',              '*/5 * * * *'),
    ('cashier_presence_cleanup', '*/30 * * * *')
  ) AS t(jobname, sched)
  LOOP
    PERFORM cron.alter_job((SELECT jobid FROM cron.job WHERE jobname = r.jobname), schedule := r.sched)
    WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = r.jobname);
  END LOOP;
END $$;

SELECT jobname, schedule, active FROM cron.job
WHERE jobname IN ('call_fallback_reconcile','expire-ride-requests','pickup-ready-jobs',
  'remind-stores-mark-ready','dineout-release-holds','pickup-dial','pickup-scan','cashier_presence_cleanup')
ORDER BY jobname;
