-- Bump the HotBite+ membership referral bounty from J$200 to J$350 (direct
-- referrer only, no upline). New enabled policy row becomes current via
-- referral_policy_at(ts) (greatest effective_from <= ts). Engine/trigger/cap
-- unchanged.
INSERT INTO public.referral_reward_policies (
  enabled, currency, direct_reward_cents, second_tier_reward_cents, max_tiers,
  monthly_cap_cents, settlement_delay_hours, carry_forward_days,
  min_order_value_cents, personal_orders_required, effective_from, notes
)
VALUES (
  true, 'JMD', 35000, 0, 1,
  2200000, 72, 60,
  100000, 3, now(),
  'HotBite+ promo: J$350 direct referrer per paying membership, no upline'
);

NOTIFY pgrst, 'reload schema';
