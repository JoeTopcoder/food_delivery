-- The driver_earnings ledger (read by the driver Earnings screen + admin margin)
-- was computing base_pay = delivery_fee * driver_pay_percent, IGNORING the
-- admin-configured distance tiers (driver_pay_tiers / resolve_driver_pay). That
-- made the ledger disagree with orders.driver_base_pay / driver_total_pay and
-- drivers.total_earnings, which already use the tiers (set by complete-delivery).
-- e.g. a 3.2 km order (tier = J$500 flat) was logged as 1250*0.60 = J$750.
-- Fix the trigger to use resolve_driver_pay and recompute existing rows.

CREATE OR REPLACE FUNCTION public.award_driver_earnings_on_delivery()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE
  v_base numeric; v_tip numeric; v_mins numeric; v_dist numeric; v_earned timestamptz;
BEGIN
  IF NEW.status = 'delivered' AND COALESCE(OLD.status,'') <> 'delivered' AND NEW.driver_id IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.driver_earnings WHERE order_id = NEW.id) THEN RETURN NEW; END IF;
    -- Prefer the order's already-resolved tiered base pay; else resolve now; else percent.
    v_base := COALESCE(
      NULLIF(NEW.driver_base_pay, 0),
      public.resolve_driver_pay(NEW.distance_km::numeric, COALESCE(NEW.delivery_fee,0)::numeric),
      ROUND((COALESCE(NEW.delivery_fee,0)::numeric)
            * COALESCE((SELECT value::numeric FROM public.app_config WHERE key='driver_pay_percent'),0.80), 2));
    v_tip  := ROUND(COALESCE(NEW.driver_tip,0)::numeric, 2);
    v_dist := COALESCE(NEW.distance_km,0)::numeric;
    v_earned := COALESCE(NEW.delivered_at, NEW.completed_at, now());
    v_mins := GREATEST(0, EXTRACT(EPOCH FROM (v_earned - COALESCE(NEW.ordered_at, NEW.created_at, v_earned)))::numeric / 60.0);
    INSERT INTO public.driver_earnings
      (driver_id, order_id, base_pay, tip, total_payout, distance_km, duration_minutes, earnings_per_hour, earnings_per_km, earned_at)
    VALUES
      (NEW.driver_id, NEW.id, v_base, v_tip, v_base + v_tip, v_dist, ROUND(v_mins,1),
       CASE WHEN v_mins > 0 THEN ROUND((v_base + v_tip) / (v_mins/60.0), 2) ELSE 0 END,
       CASE WHEN v_dist > 0 THEN ROUND((v_base + v_tip) / v_dist, 2) ELSE 0 END,
       v_earned);
  END IF;
  RETURN NEW;
END;
$$;

-- Recompute existing ledger rows to the tiered base pay (only base/total/ratios;
-- tip and other components preserved). Uses the order's stored driver_base_pay
-- when present, else the resolver.
WITH recomputed AS (
  SELECT de.id,
         COALESCE(NULLIF(o.driver_base_pay,0),
                  public.resolve_driver_pay(o.distance_km::numeric, COALESCE(o.delivery_fee,0)::numeric),
                  de.base_pay) AS new_base,
         COALESCE(de.tip,0) + COALESCE(de.distance_pay,0) + COALESCE(de.time_pay,0)
           + COALESCE(de.wait_pay,0) + COALESCE(de.boost_pay,0) + COALESCE(de.surge_pay,0)
           + COALESCE(de.floor_topup,0) AS extras
  FROM public.driver_earnings de
  JOIN public.orders o ON o.id = de.order_id
)
UPDATE public.driver_earnings de
SET base_pay = ROUND(r.new_base::numeric,2),
    total_payout = ROUND((r.new_base + r.extras)::numeric, 2),
    earnings_per_km = CASE WHEN de.distance_km > 0
                           THEN ROUND(((r.new_base + r.extras)/de.distance_km)::numeric,2) ELSE 0 END,
    earnings_per_hour = CASE WHEN de.duration_minutes > 0
                             THEN ROUND(((r.new_base + r.extras)/(de.duration_minutes/60.0))::numeric,2) ELSE 0 END
FROM recomputed r
WHERE de.id = r.id
  AND ROUND(de.base_pay::numeric,2) <> ROUND(r.new_base::numeric,2);

NOTIFY pgrst, 'reload schema';
