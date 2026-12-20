-- Admin test/mock-data hygiene. Lists orders flagged is_mock_data and lets an
-- admin delete them one at a time (with their dependent rows). Deliberately
-- NOT a mass-purge button: admin_delete_mock_order refuses any order that is
-- not flagged is_mock_data, so a real order can never be removed through here.

-- Counts of mock rows across the money-bearing tables, for the header.
CREATE OR REPLACE FUNCTION public.admin_mock_data_summary()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  RETURN jsonb_build_object(
    'orders', (SELECT count(*) FROM orders WHERE is_mock_data = true),
    'wallet_transactions', (SELECT count(*) FROM wallet_transactions WHERE is_mock_data = true),
    'driver_earnings', (SELECT count(*) FROM driver_earnings WHERE is_mock_data = true),
    'wallets', (SELECT count(*) FROM wallets WHERE is_mock_data = true)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_list_mock_orders(p_limit int DEFAULT 200)
RETURNS TABLE (
  order_id    uuid,
  restaurant  text,
  status      text,
  total_amount numeric,
  created_at  timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  RETURN QUERY
    SELECT o.id, COALESCE(r.name, '—'), o.status, o.total_amount::numeric,
           COALESCE(o.ordered_at, o.created_at)
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    WHERE o.is_mock_data = true
    ORDER BY COALESCE(o.ordered_at, o.created_at) DESC
    LIMIT p_limit;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_delete_mock_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_mock boolean;
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT is_mock_data INTO v_is_mock FROM orders WHERE id = p_order_id;
  IF v_is_mock IS NULL THEN
    RAISE EXCEPTION 'Order not found';
  END IF;
  IF v_is_mock IS DISTINCT FROM true THEN
    -- Hard guard: never let this delete a real order.
    RAISE EXCEPTION 'Refusing to delete a non-mock order';
  END IF;

  DELETE FROM order_item_sides
    WHERE order_item_id IN (SELECT id FROM order_items WHERE order_id = p_order_id);
  DELETE FROM order_items WHERE order_id = p_order_id;
  DELETE FROM driver_earnings WHERE order_id = p_order_id;
  DELETE FROM wallet_transactions WHERE order_id = p_order_id;
  DELETE FROM orders WHERE id = p_order_id AND is_mock_data = true;
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_mock_data_summary() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_list_mock_orders(int) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_delete_mock_order(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_mock_data_summary() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_mock_orders(int) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_delete_mock_order(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
