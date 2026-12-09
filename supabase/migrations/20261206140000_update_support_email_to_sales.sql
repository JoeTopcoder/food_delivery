-- Update the user-facing contact/support email from support@hotbite.app to the
-- new sales@thehotbite.com. This value is read by the app (app_config_service ->
-- AppConstants.supportEmail) and used as a FALLBACK Resend FROM address; the
-- RESEND_FROM_EMAIL secret still wins for actual sending, so delivery is
-- unaffected.
UPDATE public.app_config
SET value = 'sales@thehotbite.com', updated_at = now()
WHERE key = 'support_email';

NOTIFY pgrst, 'reload schema';
