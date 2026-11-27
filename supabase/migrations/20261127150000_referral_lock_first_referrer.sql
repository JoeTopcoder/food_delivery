-- Once a customer has a referrer attributed, they cannot switch to someone
-- else's code to farm rewards. Enforced in the customer-facing RPC only;
-- admin adjustment paths (_referral_apply_attribution directly) are unaffected.
-- Re-entering the SAME code is a harmless no-op.
CREATE OR REPLACE FUNCTION public.referral_set_referrer(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_me uuid := auth.uid(); v_ref uuid; v_cur uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING ERRCODE='28000'; END IF;

  SELECT id INTO v_ref FROM users WHERE upper(referral_code) = upper(trim(p_code));
  IF v_ref IS NULL THEN RAISE EXCEPTION 'Referral code not found'; END IF;

  -- Already referred by someone else → locked. Same code again is fine.
  v_cur := public.referral_current_referrer(v_me);
  IF v_cur IS NOT NULL AND v_cur <> v_ref THEN
    RAISE EXCEPTION 'You have already used a referral code and cannot change it'
      USING ERRCODE = 'check_violation';
  END IF;

  PERFORM public._referral_apply_attribution(v_me, v_ref, v_me, 'customer_set_by_code');
  RETURN jsonb_build_object('ok', true, 'referrer_id', v_ref);
END;
$$;

NOTIFY pgrst, 'reload schema';
