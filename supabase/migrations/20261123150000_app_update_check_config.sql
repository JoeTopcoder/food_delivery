-- Config for the in-app "update your app" gate (AppUpdateService). Live-tunable:
--  • min_version_*    — installed version below this → FORCED (blocking) update
--  • latest_version_* — installed version below this → OPTIONAL update prompt
--  • *_store_url      — where the "Update Now" button sends the user
-- Bump latest_version_* on each release; raise min_version_* to force-upgrade.
INSERT INTO public.app_config (key, value, value_type) VALUES
  ('update_check_enabled',    'true',   'string'),
  ('min_version_android',     '1.0.0',  'string'),
  ('latest_version_android',  '1.1.3',  'string'),
  ('min_version_ios',         '1.0.0',  'string'),
  ('latest_version_ios',      '1.1.3',  'string'),
  ('android_store_url',       'https://play.google.com/store/apps/details?id=sevendash.app', 'string'),
  ('ios_store_url',           '', 'string')  -- set once the iOS app is published
ON CONFLICT (key) DO NOTHING;
