-- Admin money reconciliation board: turns the "always verify against live"
-- ritual into one read-only, admin-gated call. Three integrity checks:
--   1. wallet_mismatches   — wallets whose balance <> sum(ledger). Advisory:
--      some users legitimately don't reconcile (historical direct adjustments),
--      so this flags candidates for a human to judge, largest gap first.
--   2. negative_floats     — drivers whose cash_float < 0 (platform owes them).
--   3. unpaid_deliveries   — delivered orders with a driver but NO payout ledger
--      row (or a zero payout): the driver worked but earnings weren't recorded.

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
  v_wallet jsonb;
  v_float  jsonb;
  v_unpaid jsonb;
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

  RETURN jsonb_build_object(
    'wallet_mismatches', v_wallet,
    'negative_floats', v_float,
    'unpaid_deliveries', v_unpaid,
    'counts', jsonb_build_object(
      'wallet_mismatches', jsonb_array_length(v_wallet),
      'negative_floats', jsonb_array_length(v_float),
      'unpaid_deliveries', jsonb_array_length(v_unpaid)
    ),
    'total_owed_to_drivers', COALESCE((SELECT -sum(cash_float) FROM drivers WHERE cash_float < 0), 0),
    'generated_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_reconciliation(numeric, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reconciliation(numeric, int, int) TO authenticated;

NOTIFY pgrst, 'reload schema';
