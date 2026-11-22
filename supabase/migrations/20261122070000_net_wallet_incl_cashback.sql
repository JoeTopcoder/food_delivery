-- ─────────────────────────────────────────────────────────────────────────
-- Extend wallet balance/debt netting to also apply CASHBACK to the outstanding
-- debt. Cashback is spendable at checkout, so a customer who sees it as
-- "available" expects it to reduce what they owe. Apply balance first, then
-- cashback, against the debt.
-- ─────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.net_wallet_balance_vs_debt()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_avail    numeric;
  v_apply    numeric;
  v_from_bal numeric;
  v_from_cb  numeric;
BEGIN
  v_avail := COALESCE(NEW.balance,0) + COALESCE(NEW.cashback_balance,0);
  IF v_avail > 0 AND COALESCE(NEW.debt_balance,0) > 0 THEN
    v_apply    := LEAST(v_avail, NEW.debt_balance);
    v_from_bal := LEAST(COALESCE(NEW.balance,0), v_apply);     -- balance first
    v_from_cb  := v_apply - v_from_bal;                        -- then cashback

    NEW.balance          := COALESCE(NEW.balance,0) - v_from_bal;
    NEW.cashback_balance := COALESCE(NEW.cashback_balance,0) - v_from_cb;
    NEW.debt_balance     := NEW.debt_balance - v_apply;

    INSERT INTO wallet_transactions (user_id, amount, type, status, description)
    VALUES (NEW.user_id, -v_apply, 'debt_clearance', 'completed',
            'Wallet balance applied to outstanding balance');
  END IF;
  RETURN NEW;
END;
$function$;

-- Re-settle wallets that still hold spendable funds (balance or cashback) and debt.
UPDATE public.wallets SET updated_at = now()
WHERE (COALESCE(balance,0) + COALESCE(cashback_balance,0)) > 0
  AND COALESCE(debt_balance,0) > 0;

NOTIFY pgrst, 'reload schema';
