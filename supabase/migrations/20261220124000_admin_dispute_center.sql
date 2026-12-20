-- Admin Dispute & Refund center (read-only helpers). The actual refund still
-- goes through the existing audited admin_refund_order RPC (over-refund guard +
-- wallet adjust), so no new money-moving code is added here. These two
-- functions just let the admin find an order and see its charges + what has
-- already been refunded, in one place.

CREATE OR REPLACE FUNCTION public.admin_dispute_lookup(
  p_query text DEFAULT NULL,
  p_limit int DEFAULT 40
) RETURNS TABLE (
  order_id    uuid,
  restaurant  text,
  customer    text,
  status      text,
  total_amount numeric,
  payment_method text,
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
    SELECT o.id, COALESCE(r.name, '—'),
           COALESCE(NULLIF(trim(u.name), ''), u.email, '—'),
           o.status, o.total_amount::numeric, o.payment_method,
           COALESCE(o.ordered_at, o.created_at)
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    LEFT JOIN users u ON u.id = o.user_id
    WHERE o.status <> 'draft'
      AND (
        p_query IS NULL OR trim(p_query) = ''
        OR o.id::text ILIKE trim(p_query) || '%'
        OR u.name ILIKE '%' || trim(p_query) || '%'
        OR u.email ILIKE '%' || trim(p_query) || '%'
        OR r.name ILIKE '%' || trim(p_query) || '%'
      )
    ORDER BY COALESCE(o.ordered_at, o.created_at) DESC
    LIMIT p_limit;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_dispute_detail(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v jsonb;
  v_refunded numeric;
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT COALESCE(sum(amount), 0) INTO v_refunded
    FROM refunds WHERE order_id = p_order_id AND status IN ('approved', 'processed');

  SELECT jsonb_build_object(
           'order_id', o.id,
           'restaurant', COALESCE(r.name, '—'),
           'customer', COALESCE(NULLIF(trim(u.name), ''), u.email, '—'),
           'status', o.status,
           'subtotal', o.subtotal,
           'delivery_fee', o.delivery_fee,
           'total_amount', o.total_amount,
           'payment_method', o.payment_method,
           'payment_status', COALESCE(o.payment_status, '—'),
           'created_at', COALESCE(o.ordered_at, o.created_at),
           'refunded_total', v_refunded,
           'refundable_remaining', GREATEST(COALESCE(o.total_amount, 0) - v_refunded, 0)
         ) INTO v
  FROM orders o
  LEFT JOIN restaurants r ON r.id = o.restaurant_id
  LEFT JOIN users u ON u.id = o.user_id
  WHERE o.id = p_order_id;

  IF v IS NULL THEN
    RAISE EXCEPTION 'Order not found';
  END IF;
  RETURN v;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_dispute_lookup(text, int) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_dispute_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_dispute_lookup(text, int) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_dispute_detail(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
