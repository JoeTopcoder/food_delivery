-- ─────────────────────────────────────────────────────────────────────────
-- A wallet should never hold a positive balance AND an outstanding debt at the
-- same time — the balance should pay the debt down. Previously a top-up (or any
-- credit) added to balance while a debt sat untouched, so a customer saw e.g.
-- J$322 available AND J$2052 outstanding, instead of J$0 available / J$1730 owed.
--
-- Enforce the invariant with a BEFORE trigger that nets balance against debt on
-- every wallet write (any credit path), and backfill existing wallets.
-- ─────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.net_wallet_balance_vs_debt()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_apply numeric;
BEGIN
  IF COALESCE(NEW.balance,0) > 0 AND COALESCE(NEW.debt_balance,0) > 0 THEN
    v_apply := LEAST(NEW.balance, NEW.debt_balance);
    NEW.balance      := NEW.balance - v_apply;
    NEW.debt_balance := NEW.debt_balance - v_apply;
    INSERT INTO wallet_transactions (user_id, amount, type, status, description)
    VALUES (NEW.user_id, -v_apply, 'debt_clearance', 'completed',
            'Wallet balance applied to outstanding balance');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_net_wallet_balance_vs_debt ON public.wallets;
CREATE TRIGGER trg_net_wallet_balance_vs_debt
  BEFORE INSERT OR UPDATE ON public.wallets
  FOR EACH ROW
  EXECUTE FUNCTION public.net_wallet_balance_vs_debt();

-- Backfill: settle every wallet that currently holds both. A no-op UPDATE fires
-- the trigger, which does the netting.
UPDATE public.wallets SET updated_at = now()
WHERE COALESCE(balance,0) > 0 AND COALESCE(debt_balance,0) > 0;

NOTIFY pgrst, 'reload schema';
