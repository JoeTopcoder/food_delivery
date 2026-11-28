-- ─────────────────────────────────────────────────────────────────────────
-- Admin: the restaurant-cost cash a driver fronted that the platform still owes
-- back (the "reimbursement" line in the payout run). This is the driver's
-- NEGATIVE cash float — cash paid to restaurants for order items on orders where
-- the driver had no COD to recoup it from (e.g. wallet/card prepaid orders).
--
-- Mirrors admin_driver_payout_orders: returns the most-recent restaurant_payment
-- float rows whose running total covers the driver's current amount owed
-- (abs(cash_float) when negative), each tied to its order so the payout run can
-- show WHICH orders the reimbursement is for.
-- ─────────────────────────────────────────────────────────────────────────

DROP FUNCTION IF EXISTS public.admin_driver_reimbursement_orders(uuid);

CREATE FUNCTION public.admin_driver_reimbursement_orders(p_driver_id uuid)
RETURNS TABLE(
  order_id uuid,
  receipt_number text,
  paid_at timestamptz,
  amount numeric,
  note text
)
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_owed numeric;  -- how much the platform owes the driver (abs of negative float)
BEGIN
  IF NOT (public.is_admin() OR COALESCE(auth.role(),'') = 'service_role') THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  SELECT GREATEST(-coalesce(d.cash_float,0), 0)
    INTO v_owed
  FROM drivers d WHERE d.id = p_driver_id;

  IF coalesce(v_owed, 0) <= 0.005 THEN
    RETURN;  -- float is zero or positive: nothing is owed back to the driver
  END IF;

  RETURN QUERY
  SELECT s.order_id,
         o.receipt_number,
         s.created_at,
         round(abs(s.amount)::numeric, 2),
         s.note
  FROM (
    SELECT ft.*,
           sum(abs(ft.amount)) OVER (
             ORDER BY ft.created_at DESC
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running
    FROM driver_float_transactions ft
    WHERE ft.driver_id = p_driver_id
      AND ft.type = 'restaurant_payment'
      AND ft.amount < 0
  ) s
  LEFT JOIN orders o ON o.id = s.order_id
  -- Payments that fit within the amount owed (no overshoot), matching the line.
  WHERE (s.running - abs(s.amount)) < coalesce(v_owed, 0) - 0.005
  ORDER BY s.created_at DESC;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_driver_reimbursement_orders(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_driver_reimbursement_orders(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
