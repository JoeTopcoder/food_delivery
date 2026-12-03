-- ============================================================================
-- Tithes: 10% of platform revenue (business profit) per quarter (every 3 months).
--
-- The AMOUNT DUE is computed live in the app from Platform Revenue (the same
-- cash-basis figure the admin overview shows) for the current calendar quarter,
-- and refreshes daily. This table only RECORDS payments an admin makes against a
-- quarter, so the app can show paid vs. outstanding and a payment history.
-- Admin-only (is_admin(), which requires aal2 per the admin-2FA setup).
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.tithe_payments (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  period_start  date NOT NULL,
  period_end    date NOT NULL,
  period_label  text NOT NULL,                 -- e.g. "Q4 2026 (Oct–Dec)"
  revenue_basis numeric(14,2) NOT NULL DEFAULT 0,  -- platform revenue snapshot
  amount_due    numeric(14,2) NOT NULL DEFAULT 0,  -- 10% of revenue_basis
  amount_paid   numeric(14,2) NOT NULL DEFAULT 0,
  note          text,
  paid_at       timestamptz NOT NULL DEFAULT now(),
  created_by    uuid DEFAULT auth.uid(),
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_tithe_payments_period
  ON public.tithe_payments (period_start DESC);

ALTER TABLE public.tithe_payments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tithe_payments_admin_all ON public.tithe_payments;
CREATE POLICY tithe_payments_admin_all ON public.tithe_payments
  FOR ALL TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON public.tithe_payments TO authenticated;

-- Record a tithe payment for a quarter (admin only).
CREATE OR REPLACE FUNCTION public.admin_record_tithe_payment(
  p_period_start  date,
  p_period_end    date,
  p_period_label  text,
  p_revenue_basis numeric,
  p_amount_due    numeric,
  p_amount_paid   numeric,
  p_note          text DEFAULT NULL
) RETURNS public.tithe_payments
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE v_row public.tithe_payments;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin only';
  END IF;
  IF COALESCE(p_amount_paid,0) <= 0 THEN
    RAISE EXCEPTION 'Payment amount must be positive';
  END IF;

  INSERT INTO public.tithe_payments (
    period_start, period_end, period_label, revenue_basis,
    amount_due, amount_paid, note
  ) VALUES (
    p_period_start, p_period_end, p_period_label, COALESCE(p_revenue_basis,0),
    COALESCE(p_amount_due,0), p_amount_paid, p_note
  ) RETURNING * INTO v_row;

  RETURN v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_record_tithe_payment(date,date,text,numeric,numeric,numeric,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_record_tithe_payment(date,date,text,numeric,numeric,numeric,text) TO authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
