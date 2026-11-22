-- ─────────────────────────────────────────────────────────────────────────
-- Analytics "Top restaurants": rank/measure by the restaurant's MEAL COST,
-- not the full amount the customer pays.
--
-- Before: revenue = SUM(orders.total_amount) — the whole customer bill
--   (food + HotBite markup + delivery fee + service fee + tax + tip). That
--   over-credits restaurants with fees and markup that aren't theirs.
--
-- After: revenue = SUM(COALESCE(orders.restaurant_cost_total, orders.subtotal))
--   — the restaurant's actual meal cost (the de-marked-up amount the restaurant
--   is paid under cost-plus; see restaurant_cost_total). Legacy orders with no
--   cost snapshot fall back to subtotal (which equals cost when markup is 0).
--   Ordering is by this same meal-cost figure.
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
    r.name                                                                 AS restaurant_name,
    COUNT(o.id)                                                            AS order_count,
    COALESCE(SUM(COALESCE(o.restaurant_cost_total, o.subtotal)), 0)::NUMERIC AS revenue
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
