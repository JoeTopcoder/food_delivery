-- ============================================================================
-- HotBite+ referral: switch from a ONE-TIME signup bounty to a MONTHLY payout.
-- The referrer earns J$350 for each person they referred who is an ACTIVE
-- HotBite+ member, once per calendar month, for as long as that person stays a
-- paying member. Lapsed/cancelled members earn the referrer nothing that month.
--
--  • referral_monthly_awards: idempotency ledger, one row per
--    (referrer, referred, month) so a day's run can't double-pay.
--  • referral_pay_monthly_active_members(): pays all eligible pairs for the
--    current Jamaica month; cap-aware; credits the wallet as cashback.
--  • Runs DAILY so a new member's first payout lands within a day, then recurs
--    each new month. The old one-time activation bounty is turned OFF so month 1
--    isn't paid twice.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.referral_monthly_awards (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id   uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  referred_id   uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  earning_month date NOT NULL,
  amount_cents  int  NOT NULL DEFAULT 0,
  wallet_txn_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (referrer_id, referred_id, earning_month)
);
ALTER TABLE public.referral_monthly_awards ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS referral_monthly_awards_own ON public.referral_monthly_awards;
CREATE POLICY referral_monthly_awards_own ON public.referral_monthly_awards
  FOR SELECT USING (referrer_id = auth.uid());

-- Turn OFF the one-time signup bounty (monthly payout covers month 1).
DROP TRIGGER IF EXISTS referral_membership_bounty ON public.customer_memberships;

CREATE OR REPLACE FUNCTION public.referral_pay_monthly_active_members()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  pol      referral_reward_policies%ROWTYPE;
  v_month  date;
  v_amount int;
  v_cap    int;
  v_used   int;
  v_grant  int;
  v_txn    uuid;
  v_cnt    int := 0;
  v_cents  int := 0;
  rec      record;
BEGIN
  pol := public.referral_policy_current();
  IF pol.id IS NULL OR NOT pol.enabled THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'programme_disabled');
  END IF;
  v_amount := pol.direct_reward_cents;         -- J$350
  v_cap    := pol.monthly_cap_cents;           -- anti-abuse ceiling / earner / month
  v_month  := public.hotbite_month_key(now());

  FOR rec IN
    SELECT DISTINCT a.referrer_id, a.purchaser_id AS referred_id
    FROM public.referral_attributions a
    JOIN public.users ru ON ru.id = a.referrer_id
    WHERE a.effective_to IS NULL
      AND a.referrer_id <> a.purchaser_id
      AND ru.deleted_at IS NULL                            -- skip deleted referrers
      AND public.is_hotbite_plus_member(a.purchaser_id)   -- referred is an active member NOW
  LOOP
    -- Already paid for this pair this month? skip (idempotent).
    IF EXISTS (SELECT 1 FROM public.referral_monthly_awards
               WHERE referrer_id = rec.referrer_id
                 AND referred_id = rec.referred_id
                 AND earning_month = v_month) THEN
      CONTINUE;
    END IF;

    -- Monthly cap per earner.
    INSERT INTO public.referral_cap_usage(earner_id, earning_month, earned_cents)
    VALUES (rec.referrer_id, v_month, 0) ON CONFLICT (earner_id, earning_month) DO NOTHING;
    SELECT earned_cents INTO v_used FROM public.referral_cap_usage
      WHERE earner_id = rec.referrer_id AND earning_month = v_month FOR UPDATE;
    v_grant := LEAST(v_amount, GREATEST(0, v_cap - COALESCE(v_used, 0)));
    IF v_grant <= 0 THEN CONTINUE; END IF;

    -- Credit the referrer's wallet (cashback).
    INSERT INTO public.wallets(user_id, balance, cashback_balance)
      VALUES (rec.referrer_id, 0, 0) ON CONFLICT (user_id) DO NOTHING;
    UPDATE public.wallets SET balance = COALESCE(balance,0) + (v_grant/100.0), updated_at = now()
      WHERE user_id = rec.referrer_id;
    INSERT INTO public.wallet_transactions(user_id, amount, type, payment_method, status, description)
      VALUES (rec.referrer_id, (v_grant/100.0), 'cashback', 'wallet', 'completed',
              'HotBite+ monthly referral reward')
      RETURNING id INTO v_txn;

    INSERT INTO public.referral_monthly_awards(referrer_id, referred_id, earning_month, amount_cents, wallet_txn_id)
      VALUES (rec.referrer_id, rec.referred_id, v_month, v_grant, v_txn);

    UPDATE public.referral_cap_usage SET earned_cents = earned_cents + v_grant, updated_at = now()
      WHERE earner_id = rec.referrer_id AND earning_month = v_month;

    v_cnt := v_cnt + 1; v_cents := v_cents + v_grant;
  END LOOP;

  RETURN jsonb_build_object('ok', true, 'month', v_month, 'members_paid', v_cnt, 'cents_paid', v_cents);
END;
$$;

REVOKE ALL ON FUNCTION public.referral_pay_monthly_active_members() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.referral_pay_monthly_active_members() TO service_role;

-- Daily run: first payout within a day of a new member, then each new month.
SELECT cron.unschedule('referral_monthly_active') WHERE EXISTS
  (SELECT 1 FROM cron.job WHERE jobname = 'referral_monthly_active');
SELECT cron.schedule('referral_monthly_active', '15 9 * * *',
  $cron$ SELECT public.referral_pay_monthly_active_members(); $cron$);

NOTIFY pgrst, 'reload schema';
