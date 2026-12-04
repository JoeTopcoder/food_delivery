-- Allow a promo code to be assigned to a specific customer. When set, only that
-- user can redeem the code (enforced in validate-promo by comparing the caller's
-- JWT sub). NULL = open to everyone (existing behaviour).
ALTER TABLE public.promo_codes
  ADD COLUMN IF NOT EXISTS target_user_id uuid REFERENCES public.users(id) ON DELETE CASCADE;
CREATE INDEX IF NOT EXISTS idx_promo_codes_target_user ON public.promo_codes(target_user_id);
NOTIFY pgrst, 'reload schema';
