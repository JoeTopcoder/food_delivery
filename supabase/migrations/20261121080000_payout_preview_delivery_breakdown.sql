-- ─────────────────────────────────────────────────────────────────────────
-- Payout run: show how much DELIVERY pay each driver is being paid for.
--
-- Adds two driver-only columns to preview_payout_batch:
--   delivery_count     — number of deliveries since the driver's last payout
--   delivery_earnings  — sum of their delivery payouts over that same window
-- "Since last payout" = earned after the most recent payout_batch that included
-- this driver (all-time if they've never been in a batch).
-- Restaurants return 0 / NULL for these.
-- ─────────────────────────────────────────────────────────────────────────

DROP FUNCTION IF EXISTS public.preview_payout_batch();

CREATE FUNCTION public.preview_payout_batch()
RETURNS TABLE(
  entity_type text, entity_id uuid, entity_name text,
  bank_name text, bank_branch text, bank_account_number text,
  bank_account_holder text, bank_account_type text,
  amount numeric, has_bank boolean, earnings_balance numeric,
  delivery_count integer, delivery_earnings numeric
)
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NOT (public.is_admin() OR COALESCE(auth.role(),'') = 'service_role') THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT 'driver', d.id, d.full_name, d.bank_name, d.bank_branch,
         d.bank_account_number, d.bank_account_holder, d.bank_account_type,
         round((d.total_earnings - coalesce(d.total_paid_out,0)
                - coalesce(d.cash_float,0))::numeric, 2),
         coalesce(trim(d.bank_account_number),'') <> '',
         round((d.total_earnings - coalesce(d.total_paid_out,0))::numeric, 2),
         de.cnt,
         -- Delivery pay = sum of the SAME period orders the drill-down lists, so
         -- the row total matches the detail sheet (and grocery orders count).
         de.total
  FROM drivers d
  -- The most-recent (unpaid) deliveries whose running total makes up the
  -- balance being paid this run — not the driver's lifetime deliveries.
  LEFT JOIN LATERAL (
    SELECT count(*)::integer AS cnt,
           round(coalesce(sum(s.total_payout),0)::numeric, 2) AS total
    FROM (
      SELECT sum(e.total_payout) OVER (
               ORDER BY e.earned_at DESC
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running,
             e.total_payout
      FROM driver_earnings e
      WHERE e.driver_id = d.id
    ) s
    -- The most-recent orders that FIT within the amount owed (no overshoot), so
    -- delivery pay never exceeds the actual payout.
    WHERE s.running <= (d.total_earnings - coalesce(d.total_paid_out,0)) + 0.005
  ) de ON true
  WHERE d.user_id IS NOT NULL
    AND ((d.total_earnings - coalesce(d.total_paid_out,0)) > 0.005
         OR (d.total_earnings - coalesce(d.total_paid_out,0)
             - coalesce(d.cash_float,0)) > 0.005)
  UNION ALL
  SELECT 'restaurant', r.id, r.name, r.bank_name, r.bank_branch,
         r.bank_account_number, r.bank_account_holder, r.bank_account_type,
         round((r.total_earnings - coalesce(r.total_paid_out,0))::numeric, 2),
         coalesce(trim(r.bank_account_number),'') <> '',
         round((r.total_earnings - coalesce(r.total_paid_out,0))::numeric, 2),
         0, 0::numeric
  FROM restaurants r
  WHERE r.owner_id IS NOT NULL
    AND (r.total_earnings - coalesce(r.total_paid_out,0)) > 0.005
  ORDER BY 1, 9 DESC;
END;
$function$;

NOTIFY pgrst, 'reload schema';
