-- ─────────────────────────────────────────────────────────────────────────
-- Admin: per-order delivery earnings for a driver's current pay period.
-- Lets the payout run drill into a driver and see which orders make up the
-- payout and how much the driver earns on each. Returns the same "unpaid tail"
-- deliveries the payout run counts (most-recent deliveries whose running total
-- makes up the unpaid balance).
-- ─────────────────────────────────────────────────────────────────────────

DROP FUNCTION IF EXISTS public.admin_driver_payout_orders(uuid);

CREATE FUNCTION public.admin_driver_payout_orders(p_driver_id uuid)
RETURNS TABLE(
  order_id uuid,
  receipt_number text,
  earned_at timestamptz,
  base_pay numeric,
  tip numeric,
  boost_pay numeric,
  total_payout numeric,
  distance_km numeric,
  duration_minutes numeric
)
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_balance numeric;
BEGIN
  IF NOT (public.is_admin() OR COALESCE(auth.role(),'') = 'service_role') THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  SELECT round((d.total_earnings - coalesce(d.total_paid_out,0))::numeric, 2)
    INTO v_balance
  FROM drivers d WHERE d.id = p_driver_id;

  RETURN QUERY
  SELECT s.order_id,
         o.receipt_number,
         s.earned_at,
         round(coalesce(s.base_pay,0)::numeric, 2),
         round(coalesce(s.tip,0)::numeric, 2),
         round(coalesce(s.boost_pay,0)::numeric, 2),
         round(coalesce(s.total_payout,0)::numeric, 2),
         round(coalesce(s.distance_km,0)::numeric, 2),
         round(coalesce(s.duration_minutes,0)::numeric, 1)
  FROM (
    SELECT e.*,
           sum(e.total_payout) OVER (
             ORDER BY e.earned_at DESC
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running
    FROM driver_earnings e
    WHERE e.driver_id = p_driver_id
  ) s
  LEFT JOIN orders o ON o.id = s.order_id
  -- Orders that fit within the amount owed (no overshoot), matching the row.
  WHERE s.running <= coalesce(v_balance, 0) + 0.005
  ORDER BY s.earned_at DESC;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_driver_payout_orders(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_driver_payout_orders(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
