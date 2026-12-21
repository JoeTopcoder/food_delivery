-- Stripe Radar risk level for a user, taken from their most recent card
-- payment's charge outcome (risk_level: normal | elevated | highest). Stored so
-- the admin User Management list can show it beside each name without a live
-- Stripe call per row. Populated by the sync-stripe-risk edge function
-- (backfill) and by stripe-payment on each new card charge (going forward).
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS stripe_risk_level text,
  ADD COLUMN IF NOT EXISTS stripe_risk_score integer,
  ADD COLUMN IF NOT EXISTS stripe_risk_updated_at timestamptz;

NOTIFY pgrst, 'reload schema';
