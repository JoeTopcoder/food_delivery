-- Fold Cooking Gas into the main admin financials (get_financial_statistics).
--
-- Gas orders live in gas_orders (JMD cents) and were previously ONLY visible in
-- the separate gas Financials tab. This rolls them into the company-wide numbers
-- the admin Financials screen shows, using the SAME accounting discipline as
-- get_gas_financials (migration 20261119130000):
--   • Deposits are a refundable LIABILITY — never sales or profit.
--   • Supplier payout (items − commission) is a liability, not profit.
--   • Gas platform revenue = service fees + supplier commission + delivery
--     − delivery-operator payouts.
--
-- Folding rules (so nothing is double-counted):
--   total_sales / gross_revenue  += gas cash collected (total_cents)
--   total_commission             += gas platform revenue
--   net_revenue family           += gas platform revenue (NOT gas gross)
--   monthly_sales / _commission  += gas month figures
-- Plus new gas_* keys for the breakdown (incl. supplier payout).

CREATE OR REPLACE FUNCTION public.get_financial_statistics()
RETURNS json
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  WITH cfg AS (
    SELECT COALESCE(
      (SELECT NULLIF(value,'')::numeric FROM app_config WHERE key='driver_pay_percent'),
      0.80) AS driver_pct
  ),
  oe AS (SELECT 0::numeric AS operating_expenses),
  mem AS (
    SELECT COALESCE(SUM(price_paid), 0)::numeric AS membership_revenue
    FROM customer_memberships WHERE status = 'active'
  ),
  drv AS (
    SELECT
      COALESCE(SUM(total_earnings), 0)::numeric                                   AS earned_ledger,
      COALESCE(SUM(COALESCE(total_paid_out,0)), 0)::numeric                       AS paid_ledger,
      COALESCE(SUM(GREATEST(total_earnings
                            - COALESCE(total_paid_out,0)
                            - COALESCE(cash_float,0), 0)), 0)::numeric            AS due_ledger
    FROM drivers WHERE user_id IS NOT NULL
  ),
  o AS (
    SELECT
      ord.*,
      GREATEST(COALESCE(ord.discount,0), COALESCE(ord.discount_amount,0)) AS coupon_discount,
      CASE
        WHEN COALESCE(ord.restaurant_cost_total,0) > 0 THEN ord.restaurant_cost_total
        ELSE GREATEST(COALESCE(ord.subtotal,0) - COALESCE(ord.commission_amount,0), 0)
      END AS restaurant_payout,
      CASE
        WHEN COALESCE(ord.restaurant_cost_total,0) > 0
          THEN GREATEST(COALESCE(ord.subtotal,0) - ord.restaurant_cost_total, 0)
        ELSE 0
      END AS menu_markup,
      COALESCE(ord.delivery_fee,0) * (SELECT driver_pct FROM cfg) + COALESCE(ord.driver_tip,0) AS driver_payout,
      CASE
        WHEN lower(COALESCE(ord.payment_method,'')) IN ('cash','cash_on_delivery','cod') THEN 0
        WHEN ord.stripe_fee_amount IS NOT NULL THEN ord.stripe_fee_amount
        WHEN lower(COALESCE(ord.payment_method,'')) IN ('stripe','card','credit_card','debit_card')
          THEN ROUND(((ord.subtotal * 0.029) + 0.30)::numeric, 2)
        ELSE 0
      END AS stripe_fee,
      CASE
        WHEN ord.platform_service_fee IS NOT NULL THEN ord.platform_service_fee
        ELSE GREATEST(
          COALESCE(ord.total_amount,0)
            - COALESCE(ord.subtotal,0)
            - COALESCE(ord.delivery_fee,0)
            - COALESCE(ord.tax_amount,0)
            - COALESCE(ord.driver_tip,0)
            + GREATEST(COALESCE(ord.discount,0), COALESCE(ord.discount_amount,0)),
          0)
      END AS service_fee
    FROM public.orders ord
    WHERE ord.status = 'delivered'
  ),
  agg AS (
    SELECT
      COALESCE(SUM(total_amount),0)                                   AS gross,
      COALESCE(SUM(restaurant_payout),0)                              AS restaurant_payout,
      COALESCE(SUM(menu_markup),0)                                    AS menu_markup,
      COALESCE(SUM(driver_payout),0)                                  AS driver_earned,
      COALESCE(SUM(stripe_fee),0)                                     AS stripe_fee,
      COALESCE(SUM(service_fee),0)                                    AS service_fee,
      COALESCE(SUM(coupon_discount),0)                                AS coupon_discount,
      COALESCE(SUM(delivery_fee),0)                                   AS delivery_fees,
      COALESCE(SUM(driver_tip),0)                                     AS driver_tips,
      COUNT(*)                                                        AS order_count,
      COALESCE(SUM(commission_amount
        + COALESCE(delivery_fee,0) * (1 - (SELECT driver_pct FROM cfg))
        - coupon_discount + service_fee + menu_markup), 0)           AS total_commission,
      COALESCE(SUM(CASE WHEN ordered_at >= date_trunc('month', NOW())
        THEN total_amount ELSE 0 END), 0)                            AS monthly_sales,
      COALESCE(SUM(CASE WHEN ordered_at >= date_trunc('month', NOW())
        THEN commission_amount + COALESCE(delivery_fee,0) * (1 - (SELECT driver_pct FROM cfg))
          - coupon_discount + service_fee + menu_markup ELSE 0 END), 0) AS monthly_commission
    FROM o
  ),
  -- ── Cooking Gas (JMD cents → dollars) ──────────────────────────────────────
  gas_ops AS (
    SELECT COALESCE(SUM(a.payout_cents),0)/100.0 AS gas_operator_payout
    FROM public.gas_delivery_assignments a
    JOIN public.gas_orders go2 ON go2.id = a.order_id
    WHERE go2.payment_status = 'paid' AND go2.status <> 'refunded'
      AND a.status <> 'unassigned'
  ),
  gas_raw AS (
    SELECT
      COUNT(*)                                                 AS gas_orders,
      COALESCE(SUM(go.total_cents),0)/100.0                    AS gas_total,
      COALESCE(SUM(go.items_cents),0)/100.0                    AS gas_items,
      COALESCE(SUM(go.deposit_cents),0)/100.0                  AS gas_deposits,
      COALESCE(SUM(go.delivery_cents),0)/100.0                 AS gas_delivery,
      COALESCE(SUM(go.service_fee_cents),0)/100.0              AS gas_service,
      COALESCE(SUM((go.items_cents * gs.commission_bps)/10000),0)/100.0 AS gas_commission,
      COALESCE(SUM(CASE WHEN go.placed_at >= date_trunc('month', NOW())
        THEN go.total_cents ELSE 0 END),0)/100.0              AS gas_total_month,
      COALESCE(SUM(CASE WHEN go.placed_at >= date_trunc('month', NOW())
        THEN go.service_fee_cents + (go.items_cents * gs.commission_bps)/10000 + go.delivery_cents
        ELSE 0 END),0)/100.0                                  AS gas_platform_month
    FROM public.gas_orders go
    JOIN public.gas_suppliers gs ON gs.id = go.supplier_id
    WHERE go.payment_status = 'paid' AND go.status <> 'refunded'
  ),
  gas AS (
    SELECT
      gr.*,
      (gr.gas_items - gr.gas_commission)                                           AS gas_supplier_payout,
      (gr.gas_service + gr.gas_commission + gr.gas_delivery
        - (SELECT gas_operator_payout FROM gas_ops))                               AS gas_platform_revenue
    FROM gas_raw gr
  ),
  wal AS (
    SELECT
      COALESCE(SUM(amount) FILTER (WHERE type='deposit'      AND COALESCE(status,'completed')='completed'),0) AS topups,
      COALESCE(SUM(amount) FILTER (WHERE type='deposit'      AND COALESCE(status,'completed')='completed'
                                     AND date_trunc('month', created_at)=date_trunc('month', NOW())),0)        AS topups_month,
      COALESCE(SUM(amount) FILTER (WHERE type='cashback'),0)                                                  AS cashback_issued,
      COALESCE(SUM(amount) FILTER (WHERE type='admin_credit'),0)                                              AS admin_credits
    FROM wallet_transactions
  ),
  calc AS (
    SELECT a.*,
      (SELECT operating_expenses FROM oe) AS opex,
      (SELECT membership_revenue FROM mem) AS membership_revenue,
      (SELECT earned_ledger FROM drv) AS driver_earned_ledger,
      (SELECT paid_ledger   FROM drv) AS driver_completed,
      (SELECT due_ledger    FROM drv) AS driver_outstanding,
      g.gas_total, g.gas_items, g.gas_deposits, g.gas_delivery, g.gas_service,
      g.gas_commission, g.gas_orders, g.gas_total_month, g.gas_platform_month,
      g.gas_supplier_payout, g.gas_platform_revenue
    FROM agg a CROSS JOIN gas g
  )
  SELECT json_build_object(
    'total_sales',            gross + membership_revenue + gas_total,
    'total_commission',       total_commission + gas_platform_revenue,
    'menu_markup_earnings',   menu_markup,
    'total_discounts',        coupon_discount,
    'total_delivery_fees',    delivery_fees,
    'total_driver_tips',      driver_tips,
    'total_restaurant_payout',restaurant_payout,
    'total_driver_payout',    driver_earned_ledger,
    'driver_payouts_completed', driver_completed,
    'driver_payouts_outstanding', driver_outstanding,
    'operating_expenses',     opex,
    'membership_revenue',     membership_revenue,
    'order_count',            order_count,
    'monthly_sales',          monthly_sales + gas_total_month,
    'monthly_commission',     monthly_commission + gas_platform_month,
    'gross_revenue',          gross + gas_total,
    'stripe_fees_collected',  stripe_fee,
    'platform_service_fees_collected', service_fee,
    'wallet_topups_total',          (SELECT topups FROM wal),
    'wallet_topups_month',          (SELECT topups_month FROM wal),
    'wallet_cashback_issued',       (SELECT cashback_issued FROM wal),
    'wallet_admin_credits',         (SELECT admin_credits FROM wal),
    'wallet_liability_outstanding', (SELECT COALESCE(SUM(balance),0) FROM wallets),
    -- Gas breakdown (JMD dollars). Supplier payout + deposits are liabilities.
    'gas_order_count',        gas_orders,
    'gas_total_sales',        gas_total,
    'gas_platform_revenue',   gas_platform_revenue,
    'gas_supplier_payout',    gas_supplier_payout,
    'gas_deposits_liability', gas_deposits,
    'gas_commission',         gas_commission,
    'gas_service_fees',       gas_service,
    'gas_delivery_fees',      gas_delivery,
    'accounting_net_revenue', gross - restaurant_payout - driver_earned - stripe_fee - opex + membership_revenue + gas_platform_revenue,
    'cash_based_net_revenue', gross - restaurant_payout - driver_completed - stripe_fee - opex + membership_revenue + gas_platform_revenue,
    'net_revenue',            gross - restaurant_payout - driver_earned - stripe_fee - opex + membership_revenue + gas_platform_revenue
  )
  FROM calc;
$function$;

NOTIFY pgrst, 'reload schema';
