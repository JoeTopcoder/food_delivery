-- Top Restaurants analytics: measure a restaurant's revenue by the COST of the
-- meals it sold, not the full amount the customer paid.
--
-- Under cost-plus pricing (20261121050000 / 060000 / 070000) the customer total
-- (orders.total_amount) includes the platform markup, delivery fee, service fees
-- and tax — none of which is the restaurant's money. The restaurant's share is
-- orders.restaurant_cost_total (SUM(order_items.cost_price * quantity), kept in
-- sync by trg_sync_order_cost_total).
--
-- Orders placed before cost-plus have no restaurant_cost_total; for those the
-- menu price WAS the restaurant price, so their food subtotal is the cost.
--
-- Same signature/return type as before, so the app needs no change. The admin
-- gate that 20260909000002_admin_gate_fix injected into the old body is kept
-- explicitly here — a plain CREATE OR REPLACE would otherwise drop it.

CREATE OR REPLACE FUNCTION public.get_top_restaurants(days_back INT DEFAULT 30, row_limit INT DEFAULT 10)
RETURNS TABLE(restaurant_id UUID, restaurant_name TEXT, order_count BIGINT, revenue NUMERIC)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin access required';
  END IF;

  RETURN QUERY
  SELECT
    o.restaurant_id,
    r.name AS restaurant_name,
    COUNT(o.id) AS order_count,
    COALESCE(SUM(COALESCE(o.restaurant_cost_total, o.subtotal, 0)), 0)::numeric AS revenue
  FROM public.orders o
  JOIN public.restaurants r ON r.id = o.restaurant_id
  WHERE o.created_at >= CURRENT_DATE - days_back
    AND o.status = 'delivered'
  GROUP BY o.restaurant_id, r.name
  ORDER BY revenue DESC
  LIMIT row_limit;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_top_restaurants(INT, INT) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.get_top_restaurants(INT, INT) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_top_restaurants(INT, INT) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
