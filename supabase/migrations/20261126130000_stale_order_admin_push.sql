-- Repeating push to admins for orders still 'pending' after 5 minutes, every
-- minute until actioned. Reuses the 'admins' FCM topic + send-fcm-notification
-- (which plays the loud order_alert sound). Toggle via app_config.
INSERT INTO public.app_config (key, value, value_type)
VALUES ('stale_order_alert_enabled', 'true', 'string')
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.notify_admins_stale_orders()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  _cnt   int;
  _one   uuid;
  _url   text;
  _key   text;
  _title text;
  _body  text;
BEGIN
  IF COALESCE((SELECT value FROM app_config WHERE key='stale_order_alert_enabled'),'true')
       NOT IN ('true','1') THEN
    RETURN;
  END IF;

  SELECT count(*) INTO _cnt
  FROM public.orders
  WHERE status = 'pending' AND ordered_at < now() - interval '5 minutes';

  IF _cnt = 0 THEN RETURN; END IF;

  SELECT id INTO _one
  FROM public.orders
  WHERE status = 'pending' AND ordered_at < now() - interval '5 minutes'
  ORDER BY ordered_at ASC LIMIT 1;

  _url := COALESCE(NULLIF(current_setting('app.settings.supabase_url', true),''),
                   'https://yharweliruemjexmuuxn.supabase.co')
          || '/functions/v1/send-fcm-notification';
  _key := current_setting('app.settings.service_role_key', true);
  _title := '⚠️ Orders need attention';
  _body := CASE WHEN _cnt = 1
    THEN 'Order #' || UPPER(LEFT(_one::text,8)) || ' has waited over 5 minutes without action. Tap to review.'
    ELSE _cnt || ' orders have waited over 5 minutes without action. Tap to review.' END;

  PERFORM net.http_post(
    url     := _url,
    headers := jsonb_build_object(
                 'Content-Type','application/json',
                 'Authorization','Bearer ' || COALESCE(_key, 'sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52')),
    body    := jsonb_build_object(
                 'topic','admins', 'title',_title, 'body',_body,
                 'data', jsonb_build_object('type','stale_orders_admin'))
  );
END;
$function$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname='pg_cron') THEN
    PERFORM cron.unschedule('notify-stale-orders') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname='notify-stale-orders');
    PERFORM cron.schedule('notify-stale-orders', '* * * * *', $cron$ SELECT public.notify_admins_stale_orders() $cron$);
  END IF;
END $$;
