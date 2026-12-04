-- ============================================================================
-- Driver payouts pay ONLY summed per-order earnings.
--
-- Payouts were based on the drivers.total_earnings COUNTER (total_earnings −
-- paid − float). That counter had drifted ABOVE the actual per-order rows in
-- driver_earnings for one (test) driver, so the payout included 165.75 of
-- "earnings not tied to an order" (the "Prior balance / adjustment" line).
--
-- Fix: the per-order ledger (driver_earnings) is the source of truth. We
--   1) reconcile drivers.total_earnings to the sum of its driver_earnings rows,
--   2) make create_payout_batch re-reconcile at the start of every run, and
--   3) make preview_payout_batch read the per-order sum directly,
-- so a driver can never be paid more than the deliveries they actually earned.
-- All other logic (paid/float offset, bank gating, restaurants) is unchanged.
-- ============================================================================

-- 1) One-time reconcile: total_earnings := sum of actual per-order earnings.
UPDATE public.drivers d
SET total_earnings = COALESCE((SELECT sum(e.total_payout) FROM public.driver_earnings e WHERE e.driver_id = d.id), 0),
    updated_at = now()
WHERE d.user_id IS NOT NULL
  AND d.total_earnings <> COALESCE((SELECT sum(e.total_payout) FROM public.driver_earnings e WHERE e.driver_id = d.id), 0);

-- 2) preview_payout_batch: compute driver earnings from the per-order ledger.
CREATE OR REPLACE FUNCTION public.preview_payout_batch()
RETURNS TABLE(entity_type text, entity_id uuid, entity_name text, bank_name text,
  bank_branch text, bank_account_number text, bank_account_holder text, bank_account_type text,
  amount numeric, has_bank boolean, earnings_balance numeric, delivery_count integer, delivery_earnings numeric)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NOT (public.is_admin() OR COALESCE(auth.role(),'') = 'service_role') THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT 'driver', d.id, d.full_name, d.bank_name, d.bank_branch,
         d.bank_account_number, d.bank_account_holder, d.bank_account_type,
         round((te.earn - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0))::numeric, 2),
         coalesce(trim(d.bank_account_number),'') <> '',
         round((te.earn - coalesce(d.total_paid_out,0))::numeric, 2),
         de.cnt,
         de.total
  FROM drivers d
  -- Authoritative earnings = sum of the driver's per-order rows.
  CROSS JOIN LATERAL (
    SELECT COALESCE(sum(e.total_payout),0) AS earn
    FROM driver_earnings e WHERE e.driver_id = d.id
  ) te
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
    WHERE s.running <= (te.earn - coalesce(d.total_paid_out,0)) + 0.005
  ) de ON true
  WHERE d.user_id IS NOT NULL
    AND ((te.earn - coalesce(d.total_paid_out,0)) > 0.005
         OR (te.earn - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) > 0.005)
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

-- 3) create_payout_batch: reconcile total_earnings to the per-order ledger at
--    the start of the run, so the proven paid/float/bank logic below operates on
--    per-order earnings and can never pay phantom (untied) earnings.
CREATE OR REPLACE FUNCTION public.create_payout_batch()
RETURNS TABLE(entity_type text, entity_name text, bank_name text, bank_branch text,
  bank_account_number text, bank_account_holder text, bank_account_type text, amount numeric, batch_id uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  v_uid   uuid := auth.uid();
  v_batch uuid;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM users WHERE id = v_uid AND role = 'admin') THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;

  -- Pay ONLY summed per-order earnings: sync the counter to the ledger first.
  UPDATE drivers d
    SET total_earnings = COALESCE((SELECT sum(e.total_payout) FROM driver_earnings e WHERE e.driver_id = d.id), 0),
        updated_at = now()
  WHERE d.user_id IS NOT NULL
    AND d.total_earnings <> COALESCE((SELECT sum(e.total_payout) FROM driver_earnings e WHERE e.driver_id = d.id), 0);

  INSERT INTO payout_batches (created_by) VALUES (v_uid) RETURNING id INTO v_batch;

  INSERT INTO payout_batch_items (batch_id, entity_type, entity_id, amount_paid, prev_total_paid_out, prev_cash_float)
  SELECT v_batch, 'driver', d.id,
         round((d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0))::numeric,2),
         coalesce(d.total_paid_out,0), coalesce(d.cash_float,0)
  FROM drivers d
  WHERE d.user_id IS NOT NULL AND coalesce(trim(d.bank_account_number),'') <> ''
    AND (d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) > 0.005;
  INSERT INTO payout_batch_items (batch_id, entity_type, entity_id, amount_paid, prev_total_paid_out, prev_cash_float)
  SELECT v_batch, 'driver', d.id, 0, coalesce(d.total_paid_out,0), coalesce(d.cash_float,0)
  FROM drivers d
  WHERE d.user_id IS NOT NULL
    AND (d.total_earnings - coalesce(d.total_paid_out,0)) > 0.005
    AND (d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) <= 0.005;
  INSERT INTO payout_batch_items (batch_id, entity_type, entity_id, amount_paid, prev_total_paid_out, prev_cash_float)
  SELECT v_batch, 'restaurant', r.id,
         round((r.total_earnings - coalesce(r.total_paid_out,0))::numeric,2),
         coalesce(r.total_paid_out,0), NULL
  FROM restaurants r
  WHERE r.owner_id IS NOT NULL AND coalesce(trim(r.bank_account_number),'') <> ''
    AND (r.total_earnings - coalesce(r.total_paid_out,0)) > 0.005;

  INSERT INTO payout_requests (requester_id, requester_type, driver_id, amount,
    bank_name, bank_branch, bank_account_number, bank_account_holder,
    bank_account_type, status, batch_id, processed_at, admin_notes)
  SELECT d.user_id, 'driver', d.id,
         round((d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0))::numeric,2),
         d.bank_name, d.bank_branch, d.bank_account_number, d.bank_account_holder,
         d.bank_account_type, 'completed', v_batch, now(), 'Batch payout run (net of cash float)'
  FROM drivers d
  WHERE d.user_id IS NOT NULL AND coalesce(trim(d.bank_account_number),'') <> ''
    AND (d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) > 0.005;

  UPDATE drivers d SET total_paid_out = d.total_earnings, cash_float = 0, updated_at = now()
  WHERE d.user_id IS NOT NULL AND coalesce(trim(d.bank_account_number),'') <> ''
    AND (d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) > 0.005;

  UPDATE drivers d
    SET cash_float = coalesce(d.cash_float,0) - (d.total_earnings - coalesce(d.total_paid_out,0)),
        total_paid_out = d.total_earnings, updated_at = now()
  WHERE d.user_id IS NOT NULL
    AND (d.total_earnings - coalesce(d.total_paid_out,0)) > 0.005
    AND (d.total_earnings - coalesce(d.total_paid_out,0) - coalesce(d.cash_float,0)) <= 0.005;

  INSERT INTO payout_requests (requester_id, requester_type, restaurant_id, amount,
    bank_name, bank_branch, bank_account_number, bank_account_holder,
    bank_account_type, status, batch_id, processed_at, admin_notes)
  SELECT r.owner_id, 'restaurant', r.id,
         round((r.total_earnings - coalesce(r.total_paid_out,0))::numeric,2),
         r.bank_name, r.bank_branch, r.bank_account_number, r.bank_account_holder,
         r.bank_account_type, 'completed', v_batch, now(), 'Batch payout run'
  FROM restaurants r
  WHERE r.owner_id IS NOT NULL AND coalesce(trim(r.bank_account_number),'') <> ''
    AND (r.total_earnings - coalesce(r.total_paid_out,0)) > 0.005;

  UPDATE restaurants r SET total_paid_out = r.total_earnings, updated_at = now()
  WHERE r.owner_id IS NOT NULL AND coalesce(trim(r.bank_account_number),'') <> ''
    AND (r.total_earnings - coalesce(r.total_paid_out,0)) > 0.005;

  UPDATE payout_batches SET
    total_amount = (SELECT coalesce(sum(pr.amount),0) FROM payout_requests pr WHERE pr.batch_id = v_batch),
    item_count   = (SELECT count(*) FROM payout_requests pr WHERE pr.batch_id = v_batch)
  WHERE id = v_batch;

  RETURN QUERY
  SELECT pr.requester_type,
         CASE WHEN pr.requester_type = 'driver'
              THEN (SELECT full_name FROM drivers WHERE id = pr.driver_id)
              ELSE (SELECT name FROM restaurants WHERE id = pr.restaurant_id) END,
         pr.bank_name, pr.bank_branch, pr.bank_account_number,
         pr.bank_account_holder, pr.bank_account_type, pr.amount::numeric, pr.batch_id
  FROM payout_requests pr WHERE pr.batch_id = v_batch
  ORDER BY pr.requester_type, pr.amount DESC;
END;
$function$;

NOTIFY pgrst, 'reload schema';
