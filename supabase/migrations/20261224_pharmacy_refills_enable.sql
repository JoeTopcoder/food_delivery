-- Enable customer prescription refills. request_pharmacy_refill() hard-gates on
-- pharmacy_refills_enabled; it was off, so "Request refill" returned 42501
-- (surfaced as a permission error). Turning it on lets a completed prescription
-- be re-sent to the pharmacist queue. Controlled/cold-chain stay OFF (compliance).
UPDATE public.app_config SET value = 'true' WHERE key = 'pharmacy_refills_enabled';

NOTIFY pgrst, 'reload schema';
