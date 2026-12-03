-- Referral earning tiers as two referral-count bands:
--   Tier 1 (base/customer): 0-499 direct referrals
--   Tier 2 (builder):       500-999999 direct referrals
-- Promotion is by referral count only (order-based path disabled) and the 3rd
-- (leader) tier is pushed out of reach, leaving two effective tiers.
-- app_config drives both the DB update_earning_tier() function and the app's
-- EarningConfig (hydrated at startup), so this is the single source of truth.
UPDATE app_config SET value='500'    WHERE key='earning_builder_min_refs';
UPDATE app_config SET value='999999' WHERE key='earning_builder_min_orders';
UPDATE app_config SET value='999999' WHERE key='earning_leader_min_refs';
UPDATE app_config SET value='999999' WHERE key='earning_leader_min_orders';
NOTIFY pgrst, 'reload schema';
