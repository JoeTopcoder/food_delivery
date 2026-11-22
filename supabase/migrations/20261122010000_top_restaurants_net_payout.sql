-- ─────────────────────────────────────────────────────────────────────────
-- Analytics "Top restaurants": measure by the restaurant's NET PAYOUT
-- (meal cost minus HotBite commission), matching the Financials screen's
-- restaurant-payout definition.
--
-- Supersedes 20261122000000 (which used gross meal cost). Now:
--   revenue = SUM( GREATEST( COALESCE(restaurant_cost_total, subtotal)
--                            - COALESCE(commission_amount, 0), 0) )
--
-- restaurant_cost_total is the de-marked-up meal cost under cost-plus
-- (subtotal fallback for legacy orders); commission is HotBite's cut. On
-- cost-plus orders commission is 0, so there is no double-subtraction of the
-- platform's take. Floored at 0 so a commission ≥ cost never goes negative.
-- ─────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.get_top_restaurants(days_back integer DEFAULT 30, row_limit integer DEFAULT 10)
 RETURNS TABLE(restaurant_id uuid, restaurant_name text, order_count bigint, revenue numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin access required';
  END IF;
  RETURN QUERY
  SELECT
    o.restaurant_id,
    r.name                                                               AS restaurant_name,
    COUNT(o.id)                                                          AS order_count,
    COALESCE(SUM(GREATEST(
      COALESCE(o.restaurant_cost_total, o.subtotal)
        - COALESCE(o.commission_amount, 0), 0)), 0)::NUMERIC             AS revenue
  FROM public.orders o
  JOIN public.restaurants r ON r.id = o.restaurant_id
  WHERE COALESCE(o.ordered_at, o.created_at) >= CURRENT_DATE - days_back
    AND o.status = 'delivered'
  GROUP BY o.restaurant_id, r.name
  ORDER BY revenue DESC
  LIMIT row_limit;
END;
$function$;

NOTIFY pgrst, 'reload schema';
