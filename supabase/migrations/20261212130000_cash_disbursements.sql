-- Cash disbursements ledger: a dated record of money that actually LEFT the
-- platform (driver and restaurant payouts). Today payouts only bump running
-- totals (drivers.total_paid_out / restaurants.total_paid_out) with no date, so
-- the Cash Flow screen can only attribute cash-out to order dates (accrual).
-- This starts capturing real disbursement dates GOING FORWARD, via triggers on
-- those running totals — so no payout code path has to change, and every path
-- (Stripe, manual, batch) is covered. Once this has history, admin_cash_flow
-- can switch its cash-out line to true bank-cash timing.

CREATE TABLE IF NOT EXISTS public.cash_disbursements (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind         text NOT NULL CHECK (kind IN ('driver','restaurant','other')),
  recipient_id uuid,
  amount       numeric NOT NULL CHECK (amount >= 0),
  currency     text NOT NULL DEFAULT 'JMD',
  occurred_at  timestamptz NOT NULL DEFAULT now(),
  source       text,
  metadata     jsonb,
  created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_cash_disbursements_occurred
  ON public.cash_disbursements (occurred_at);
CREATE INDEX IF NOT EXISTS idx_cash_disbursements_kind
  ON public.cash_disbursements (kind, occurred_at);

ALTER TABLE public.cash_disbursements ENABLE ROW LEVEL SECURITY;

-- Admin-only read; writes happen through the SECURITY DEFINER trigger (which
-- bypasses RLS), so no INSERT policy is granted to clients.
DROP POLICY IF EXISTS cash_disbursements_admin_read ON public.cash_disbursements;
CREATE POLICY cash_disbursements_admin_read ON public.cash_disbursements
  FOR SELECT USING (public.is_admin());

-- ── Trigger: log the delta whenever a payout running-total increases ────────
CREATE OR REPLACE FUNCTION public.log_cash_disbursement_from_total()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  v_old numeric := COALESCE(OLD.total_paid_out, 0);
  v_new numeric := COALESCE(NEW.total_paid_out, 0);
  v_kind text := TG_ARGV[0];
BEGIN
  IF v_new > v_old THEN
    INSERT INTO public.cash_disbursements (kind, recipient_id, amount, source, metadata)
    VALUES (
      v_kind,
      NEW.id,
      v_new - v_old,
      'total_paid_out_trigger',
      jsonb_build_object('old_total', v_old, 'new_total', v_new)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_driver_disbursement ON public.drivers;
CREATE TRIGGER trg_driver_disbursement
  AFTER UPDATE OF total_paid_out ON public.drivers
  FOR EACH ROW
  WHEN (COALESCE(NEW.total_paid_out,0) > COALESCE(OLD.total_paid_out,0))
  EXECUTE FUNCTION public.log_cash_disbursement_from_total('driver');

DROP TRIGGER IF EXISTS trg_restaurant_disbursement ON public.restaurants;
CREATE TRIGGER trg_restaurant_disbursement
  AFTER UPDATE OF total_paid_out ON public.restaurants
  FOR EACH ROW
  WHEN (COALESCE(NEW.total_paid_out,0) > COALESCE(OLD.total_paid_out,0))
  EXECUTE FUNCTION public.log_cash_disbursement_from_total('restaurant');

NOTIFY pgrst, 'reload schema';
