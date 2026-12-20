-- Admin action for the Reconciliation screen's "Unpaid deliveries" list:
-- create (or fill in) the driver_earnings ledger row for a delivered order,
-- using the SAME tiered logic as award_driver_earnings_on_delivery. Used when
-- the delivery trigger never fired (e.g. the driver-pay tier bug), so a driver
-- worked but no payout was recorded. is_admin()-gated; refuses non-delivered
-- orders and orders already paid a non-zero amount.

CREATE OR REPLACE FUNCTION public.admin_recompute_delivery_pay(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  o          orders%ROWTYPE;
  v_base     numeric;
  v_tip      numeric;
  v_dist     numeric;
  v_mins     numeric;
  v_earned   timestamptz;
  v_existing driver_earnings%ROWTYPE;
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT * INTO o FROM orders WHERE id = p_order_id;
  IF o.id IS NULL THEN RAISE EXCEPTION 'Order not found'; END IF;
  IF o.status <> 'delivered' THEN RAISE EXCEPTION 'Order is not delivered'; END IF;
  IF o.driver_id IS NULL THEN RAISE EXCEPTION 'Order has no driver'; END IF;

  SELECT * INTO v_existing FROM driver_earnings WHERE order_id = p_order_id;
  IF v_existing.id IS NOT NULL AND COALESCE(v_existing.total_payout, 0) > 0 THEN
    RAISE EXCEPTION 'Order already has a recorded payout';
  END IF;

  -- Same precedence as the delivery trigger: order's resolved base pay, else
  -- resolve by distance tier now, else the percent fallback.
  v_base := COALESCE(
    NULLIF(o.driver_base_pay, 0),
    public.resolve_driver_pay(o.distance_km::numeric, COALESCE(o.delivery_fee, 0)::numeric),
    ROUND((COALESCE(o.delivery_fee, 0)::numeric)
          * COALESCE((SELECT value::numeric FROM app_config WHERE key = 'driver_pay_percent'), 0.80), 2));
  v_tip   := ROUND(COALESCE(o.driver_tip, 0)::numeric, 2);
  v_dist  := COALESCE(o.distance_km, 0)::numeric;
  v_earned := COALESCE(o.delivered_at, o.completed_at, now());
  v_mins  := GREATEST(0, EXTRACT(EPOCH FROM (v_earned - COALESCE(o.ordered_at, o.created_at, v_earned)))::numeric / 60.0);

  IF v_existing.id IS NOT NULL THEN
    UPDATE driver_earnings
    SET base_pay = ROUND(v_base, 2),
        tip = v_tip,
        total_payout = ROUND(v_base + v_tip, 2),
        distance_km = v_dist,
        duration_minutes = ROUND(v_mins, 1),
        earnings_per_hour = CASE WHEN v_mins > 0 THEN ROUND((v_base + v_tip) / (v_mins / 60.0), 2) ELSE 0 END,
        earnings_per_km = CASE WHEN v_dist > 0 THEN ROUND((v_base + v_tip) / v_dist, 2) ELSE 0 END,
        earned_at = v_earned
    WHERE id = v_existing.id;
  ELSE
    INSERT INTO driver_earnings
      (driver_id, order_id, base_pay, tip, total_payout, distance_km, duration_minutes, earnings_per_hour, earnings_per_km, earned_at)
    VALUES
      (o.driver_id, o.id, ROUND(v_base, 2), v_tip, ROUND(v_base + v_tip, 2), v_dist, ROUND(v_mins, 1),
       CASE WHEN v_mins > 0 THEN ROUND((v_base + v_tip) / (v_mins / 60.0), 2) ELSE 0 END,
       CASE WHEN v_dist > 0 THEN ROUND((v_base + v_tip) / v_dist, 2) ELSE 0 END,
       v_earned);
  END IF;

  RETURN jsonb_build_object(
    'order_id', o.id,
    'base_pay', ROUND(v_base, 2),
    'tip', v_tip,
    'total_payout', ROUND(v_base + v_tip, 2)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_recompute_delivery_pay(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_recompute_delivery_pay(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
