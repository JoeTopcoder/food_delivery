-- Cash Flow (admin): money IN vs money OUT over time, netted to each order's
-- date, bucketed by day / week / month. Reuses the same per-order cost model as
-- get_financial_statistics so the numbers reconcile with the Financials screen.
--
-- Scope: the orders table carries BOTH food and grocery (there is no separate
-- grocery_orders table), so this already spans those verticals. Rides are
-- unioned in (final_fare on completed rides). Laundry / car / gas / pharmacy are
-- near-empty pilots today and are left as marked extension points below.
--
-- Basis: attributed to the order's delivery date (accrual-timed). True
-- bank-cash disbursement timing will come from cash_disbursements once payouts
-- are logged there (separate migration).

CREATE OR REPLACE FUNCTION public.admin_cash_flow(
  p_from timestamptz,
  p_to   timestamptz,
  p_granularity text DEFAULT 'day'
)
RETURNS json
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  v_gran text;
  v_driver_pct numeric;
  v_result json;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin only' USING ERRCODE = '42501';
  END IF;

  -- Whitelist the bucket size (goes straight into date_trunc).
  v_gran := CASE lower(COALESCE(p_granularity,'day'))
              WHEN 'week'  THEN 'week'
              WHEN 'month' THEN 'month'
              ELSE 'day'
            END;

  SELECT COALESCE(
           (SELECT NULLIF(value,'')::numeric FROM app_config WHERE key='driver_pay_percent'),
           0.80)
  INTO v_driver_pct;

  WITH
  -- ── Per-order cash movement (food + grocery, both live in `orders`) ──────
  o AS (
    SELECT
      date_trunc(v_gran, COALESCE(ord.delivered_at, ord.ordered_at)) AS bucket,
      COALESCE(ord.total_amount,0) AS cash_in,
      CASE
        WHEN COALESCE(ord.restaurant_cost_total,0) > 0 THEN ord.restaurant_cost_total
        ELSE GREATEST(COALESCE(ord.subtotal,0) - COALESCE(ord.commission_amount,0), 0)
      END AS restaurant_cost,
      COALESCE(ord.delivery_fee,0) * v_driver_pct + COALESCE(ord.driver_tip,0) AS driver_pay,
      CASE
        WHEN lower(COALESCE(ord.payment_method,'')) IN ('cash','cash_on_delivery','cod') THEN 0
        WHEN ord.stripe_fee_amount IS NOT NULL THEN ord.stripe_fee_amount
        WHEN lower(COALESCE(ord.payment_method,'')) IN ('stripe','card','credit_card','debit_card')
          THEN ROUND(((ord.subtotal * 0.029) + 0.30)::numeric, 2)
        ELSE 0
      END AS stripe_fee,
      CASE WHEN lower(COALESCE(ord.payment_method,'')) IN ('cash','cash_on_delivery','cod')
           THEN COALESCE(ord.total_amount,0) ELSE 0 END AS cash_pay_in,
      CASE WHEN lower(COALESCE(ord.payment_method,'')) IN ('wallet','wallet_balance')
           THEN COALESCE(ord.total_amount,0) ELSE 0 END AS wallet_pay_in,
      CASE WHEN lower(COALESCE(ord.payment_method,'')) IN ('stripe','card','credit_card','debit_card')
           THEN COALESCE(ord.total_amount,0) ELSE 0 END AS card_pay_in,
      1 AS order_count
    FROM public.orders ord
    WHERE ord.status = 'delivered'
      AND COALESCE(ord.delivered_at, ord.ordered_at) >= p_from
      AND COALESCE(ord.delivered_at, ord.ordered_at) <  p_to
  ),
  -- ── Rides (final fare on completed rides) ───────────────────────────────
  r AS (
    SELECT
      date_trunc(v_gran, COALESCE(rr.completed_at, rr.created_at)) AS bucket,
      COALESCE(rr.final_fare, rr.estimated_fare, 0) AS cash_in,
      0::numeric AS restaurant_cost,
      COALESCE(rr.final_fare, rr.estimated_fare, 0) * v_driver_pct AS driver_pay,
      COALESCE(rr.stripe_fee_amount, 0) AS stripe_fee,
      0::numeric AS cash_pay_in,
      0::numeric AS wallet_pay_in,
      COALESCE(rr.final_fare, rr.estimated_fare, 0) AS card_pay_in,
      1 AS order_count
    FROM public.ride_requests rr
    WHERE rr.ride_status = 'completed'
      AND COALESCE(rr.completed_at, rr.created_at) >= p_from
      AND COALESCE(rr.completed_at, rr.created_at) <  p_to
  ),
  -- EXTENSION POINT: union laundry_bookings / car_service_bookings / gas /
  -- pharmacy here as they go live (same column shape as o/r above).
  moves AS (
    SELECT * FROM o
    UNION ALL SELECT * FROM r
  ),
  -- ── Refunds + cashback paid out to customers (cash OUT, by paid date) ────
  refunds AS (
    SELECT date_trunc(v_gran, created_at) AS bucket,
           SUM(ABS(amount)) AS refund_out
    FROM public.wallet_transactions
    WHERE type IN ('refund','cashback')
      AND created_at >= p_from AND created_at < p_to
    GROUP BY 1
  ),
  -- ── Wallet top-ups (informational: real cash in, but customer credit) ────
  topups AS (
    SELECT date_trunc(v_gran, created_at) AS bucket,
           SUM(amount) AS topup_in
    FROM public.wallet_transactions
    WHERE type = 'deposit' AND COALESCE(status,'completed') = 'completed'
      AND created_at >= p_from AND created_at < p_to
    GROUP BY 1
  ),
  grouped AS (
    SELECT
      bucket,
      SUM(cash_in)         AS cash_in,
      SUM(restaurant_cost) AS restaurant_cost,
      SUM(driver_pay)      AS driver_pay,
      SUM(stripe_fee)      AS stripe_fee,
      SUM(cash_pay_in)     AS cash_pay_in,
      SUM(wallet_pay_in)   AS wallet_pay_in,
      SUM(card_pay_in)     AS card_pay_in,
      SUM(order_count)     AS order_count
    FROM moves GROUP BY bucket
  ),
  merged AS (
    SELECT
      COALESCE(g.bucket, rf.bucket, tu.bucket) AS bucket,
      COALESCE(g.cash_in,0)         AS cash_in,
      COALESCE(g.restaurant_cost,0) AS restaurant_cost,
      COALESCE(g.driver_pay,0)      AS driver_pay,
      COALESCE(g.stripe_fee,0)      AS stripe_fee,
      COALESCE(rf.refund_out,0)     AS refund_out,
      COALESCE(tu.topup_in,0)       AS topup_in,
      COALESCE(g.cash_pay_in,0)     AS cash_pay_in,
      COALESCE(g.wallet_pay_in,0)   AS wallet_pay_in,
      COALESCE(g.card_pay_in,0)     AS card_pay_in,
      COALESCE(g.order_count,0)     AS order_count
    FROM grouped g
    FULL JOIN refunds rf ON rf.bucket = g.bucket
    FULL JOIN topups  tu ON tu.bucket = COALESCE(g.bucket, rf.bucket)
  ),
  rows AS (
    SELECT
      bucket,
      cash_in::numeric         AS cash_in,
      restaurant_cost::numeric AS restaurant_cost,
      driver_pay::numeric      AS driver_pay,
      stripe_fee::numeric      AS stripe_fee,
      refund_out::numeric      AS refund_out,
      -- Cash out = money paid to run the order (restaurant + driver + processor).
      -- Refunds/cashback are customer WALLET credits (a liability, not bank cash
      -- leaving), so they are reported separately and kept OUT of net — folding
      -- them in understated profit and flipped it negative.
      (restaurant_cost + driver_pay + stripe_fee)::numeric AS cash_out,
      (cash_in - (restaurant_cost + driver_pay + stripe_fee))::numeric AS net,
      topup_in::numeric        AS topup_in,
      cash_pay_in::numeric     AS cash_pay_in,
      wallet_pay_in::numeric   AS wallet_pay_in,
      card_pay_in::numeric     AS card_pay_in,
      order_count
    FROM merged
  )
  SELECT json_build_object(
    'granularity', v_gran,
    'from', p_from,
    'to',   p_to,
    'buckets', COALESCE((
      SELECT json_agg(json_build_object(
        'bucket',          bucket,
        'cash_in',         ROUND(cash_in,2),
        'restaurant_cost', ROUND(restaurant_cost,2),
        'driver_pay',      ROUND(driver_pay,2),
        'stripe_fee',      ROUND(stripe_fee,2),
        'refunds',         ROUND(refund_out,2),
        'cash_out',        ROUND(cash_out,2),
        'net',             ROUND(net,2),
        'topups',          ROUND(topup_in,2),
        'order_count',     order_count
      ) ORDER BY bucket)
      FROM rows), '[]'::json),
    'totals', (
      SELECT json_build_object(
        'cash_in',         ROUND(COALESCE(SUM(cash_in),0),2),
        'restaurant_cost', ROUND(COALESCE(SUM(restaurant_cost),0),2),
        'driver_pay',      ROUND(COALESCE(SUM(driver_pay),0),2),
        'stripe_fee',      ROUND(COALESCE(SUM(stripe_fee),0),2),
        'refunds',         ROUND(COALESCE(SUM(refund_out),0),2),
        'cash_out',        ROUND(COALESCE(SUM(cash_out),0),2),
        'net',             ROUND(COALESCE(SUM(net),0),2),
        'topups',          ROUND(COALESCE(SUM(topup_in),0),2),
        'order_count',     COALESCE(SUM(order_count),0),
        'revenue',         ROUND(COALESCE(SUM(cash_in),0),2),
        'profit',          ROUND(COALESCE(SUM(net),0),2),
        'cash_pay_in',     ROUND(COALESCE(SUM(cash_pay_in),0),2),
        'wallet_pay_in',   ROUND(COALESCE(SUM(wallet_pay_in),0),2),
        'card_pay_in',     ROUND(COALESCE(SUM(card_pay_in),0),2)
      ) FROM rows)
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_cash_flow(timestamptz, timestamptz, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_cash_flow(timestamptz, timestamptz, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
