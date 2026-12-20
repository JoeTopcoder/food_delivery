-- Add a "Payouts due" section to admin_reconciliation: drivers the platform
-- owes an unpaid earnings balance, using the SAME authoritative formula as
-- preview_payout_batch:  sum(driver_earnings.total_payout) - total_paid_out
-- - cash_float. This is the "available payout" admins expect to see here, not
-- only negative floats. Kept separate from the integrity "issues" count since
-- an outstanding payout is normal until the next payout run.

CREATE OR REPLACE FUNCTION public.admin_reconciliation(
  p_wallet_epsilon numeric DEFAULT 1.0,
  p_days int DEFAULT 30,
  p_limit int DEFAULT 100
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_wallet  jsonb;
  v_float   jsonb;
  v_unpaid  jsonb;
  v_payouts jsonb;
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT COALESCE(jsonb_agg(x ORDER BY gap DESC), '[]'::jsonb) INTO v_wallet
  FROM (
    SELECT jsonb_build_object(
             'user_id', w.user_id,
             'name', COALESCE(NULLIF(trim(u.name), ''), u.email, '—'),
             'balance', w.balance,
             'ledger_sum', led.s,
             'diff', round((w.balance - led.s)::numeric, 2)
           ) AS x,
           abs(w.balance - led.s) AS gap
    FROM wallets w
    JOIN users u ON u.id = w.user_id
    CROSS JOIN LATERAL (
      SELECT COALESCE(sum(wt.amount), 0)::numeric AS s
      FROM wallet_transactions wt
      WHERE wt.user_id = w.user_id
        AND COALESCE(wt.status, 'completed') <> 'failed'
        AND COALESCE(wt.is_mock_data, false) = false
    ) led
    WHERE COALESCE(w.is_mock_data, false) = false
      AND abs(w.balance - led.s) > p_wallet_epsilon
    LIMIT p_limit
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY owed DESC), '[]'::jsonb) INTO v_float
  FROM (
    SELECT jsonb_build_object(
             'driver_id', d.id,
             'name', COALESCE(NULLIF(trim(u.name), ''), u.email, 'Driver'),
             'phone', u.phone,
             'cash_float', d.cash_float
           ) AS x,
           -d.cash_float AS owed
    FROM drivers d
    JOIN users u ON u.id = d.user_id
    WHERE d.cash_float < 0
    LIMIT p_limit
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY when_ms DESC), '[]'::jsonb) INTO v_unpaid
  FROM (
    SELECT jsonb_build_object(
             'order_id', o.id,
             'restaurant', COALESCE(r.name, '—'),
             'total', o.total_amount,
             'delivered_at', o.delivered_at,
             'has_ledger', de.id IS NOT NULL,
             'payout', COALESCE(de.total_payout, 0)
           ) AS x,
           EXTRACT(EPOCH FROM COALESCE(o.delivered_at, o.ordered_at, o.created_at)) AS when_ms
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    LEFT JOIN driver_earnings de ON de.order_id = o.id
    WHERE o.status = 'delivered'
      AND o.driver_id IS NOT NULL
      AND COALESCE(o.delivered_at, o.ordered_at, o.created_at) > now() - make_interval(days => p_days)
      AND (de.id IS NULL OR COALESCE(de.total_payout, 0) = 0)
    LIMIT p_limit
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY amt DESC), '[]'::jsonb) INTO v_payouts
  FROM (
    SELECT jsonb_build_object(
             'driver_id', d.id,
             'name', COALESCE(NULLIF(trim(d.full_name), ''),
                              NULLIF(trim(u.name), ''), u.email, 'Driver'),
             'amount', round((te.earn - COALESCE(d.total_paid_out, 0) - COALESCE(d.cash_float, 0))::numeric, 2),
             'earnings_balance', round((te.earn - COALESCE(d.total_paid_out, 0))::numeric, 2),
             'has_bank', COALESCE(trim(d.bank_account_number), '') <> ''
           ) AS x,
           (te.earn - COALESCE(d.total_paid_out, 0) - COALESCE(d.cash_float, 0)) AS amt
    FROM drivers d
    JOIN users u ON u.id = d.user_id
    CROSS JOIN LATERAL (
      SELECT COALESCE(sum(e.total_payout), 0) AS earn
      FROM driver_earnings e WHERE e.driver_id = d.id
    ) te
    WHERE (te.earn - COALESCE(d.total_paid_out, 0) - COALESCE(d.cash_float, 0)) > p_wallet_epsilon
    LIMIT p_limit
  ) s;

  RETURN jsonb_build_object(
    'wallet_mismatches', v_wallet,
    'negative_floats', v_float,
    'unpaid_deliveries', v_unpaid,
    'driver_payouts_due', v_payouts,
    'counts', jsonb_build_object(
      'wallet_mismatches', jsonb_array_length(v_wallet),
      'negative_floats', jsonb_array_length(v_float),
      'unpaid_deliveries', jsonb_array_length(v_unpaid),
      'driver_payouts_due', jsonb_array_length(v_payouts)
    ),
    'total_owed_to_drivers', COALESCE((SELECT -sum(cash_float) FROM drivers WHERE cash_float < 0), 0),
    'total_payable_to_drivers', COALESCE((
      SELECT sum(amt) FROM (
        SELECT (COALESCE((SELECT sum(e.total_payout) FROM driver_earnings e WHERE e.driver_id = d.id), 0)
                - COALESCE(d.total_paid_out, 0) - COALESCE(d.cash_float, 0)) AS amt
        FROM drivers d WHERE d.user_id IS NOT NULL
      ) q WHERE amt > p_wallet_epsilon), 0),
    'generated_at', now()
  );
END;
$$;

NOTIFY pgrst, 'reload schema';
