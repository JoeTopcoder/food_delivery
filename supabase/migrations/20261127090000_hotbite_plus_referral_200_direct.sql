-- ============================================================================
-- Promote HotBite+ via the membership referral bounty.
--   • Turn the referral programme back ON (it was paused).
--   • Pay the DIRECT referrer J$200 the moment a referred user activates a
--     paid HotBite+ membership. No upline/tier-2 payout.
--   • Reuses the existing membership-signup bounty engine, trigger, idempotency
--     (one reward per membership+earner), and monthly cap.
--
-- The engine (20260926170000_referral_membership_signup_bounty) already fires
-- `referral_award_for_membership` on INSERT of an active customer_memberships
-- row. referral_policy_at(ts) picks the policy with the greatest effective_from
-- <= ts, so inserting a new enabled row makes it the live policy going forward.
-- ============================================================================

-- New live policy: J$200 direct, nothing upline.
INSERT INTO public.referral_reward_policies (
  enabled,
  currency,
  direct_reward_cents,          -- J$200.00  (tier 1 / direct referrer)
  second_tier_reward_cents,     -- 0 → upline earns nothing
  max_tiers,
  monthly_cap_cents,            -- keep the existing anti-abuse ceiling
  settlement_delay_hours,
  carry_forward_days,
  min_order_value_cents,
  personal_orders_required,
  effective_from,
  notes
)
VALUES (
  true,
  'JMD',
  20000,
  0,
  1,
  2200000,
  72,
  60,
  100000,
  3,
  now(),
  'HotBite+ promo: J$200 direct referrer per paying membership, no upline'
);

-- Guard: with a direct-only payout the membership award must not try to grant a
-- tier-2 reward (which would otherwise write a noisy zero audit row). Skip the
-- upline entirely whenever second_tier_reward_cents <= 0.
CREATE OR REPLACE FUNCTION public.referral_award_for_membership(p_membership_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  m   customer_memberships%ROWTYPE;
  pol referral_reward_policies%ROWTYPE;
  v_month date; v_t1 uuid; v_t2 uuid; v_g1 int := 0; v_g2 int := 0;
BEGIN
  SELECT * INTO m FROM customer_memberships WHERE id = p_membership_id;
  IF NOT FOUND OR m.status <> 'active' THEN
    RETURN jsonb_build_object('ok',false,'reason','no_active_membership');
  END IF;

  pol := public.referral_policy_at(m.created_at);
  IF pol.id IS NULL OR NOT pol.enabled THEN
    RETURN jsonb_build_object('ok',false,'reason','programme_disabled');
  END IF;

  v_month := public.hotbite_month_key(m.created_at);

  -- Tier 1: the new member's referrer at signup time.
  v_t1 := public.referral_referrer_at(m.user_id, m.created_at);
  IF v_t1 IS NOT NULL THEN
    v_g1 := public._referral_grant_membership(
              v_t1, m.user_id, p_membership_id, 1::smallint, pol.direct_reward_cents, v_month, pol.id);
    -- Tier 2: only when the policy actually pays an upline.
    IF pol.second_tier_reward_cents > 0 THEN
      v_t2 := public.referral_referrer_at(v_t1, m.created_at);
      IF v_t2 IS NOT NULL THEN
        v_g2 := public._referral_grant_membership(
                  v_t2, m.user_id, p_membership_id, 2::smallint, pol.second_tier_reward_cents, v_month, pol.id);
      END IF;
    END IF;
  END IF;

  RETURN jsonb_build_object('ok',true,'tier1_earner',v_t1,'tier1_cents',v_g1,
                            'tier2_earner',v_t2,'tier2_cents',v_g2,'earning_month',v_month);
END; $$;

REVOKE ALL ON FUNCTION public.referral_award_for_membership(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.referral_award_for_membership(uuid) TO service_role;

NOTIFY pgrst, 'reload schema';
