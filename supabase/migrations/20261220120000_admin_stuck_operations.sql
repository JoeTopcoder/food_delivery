-- Admin "Stuck Operations" monitor: one call that surfaces everything that is
-- silently stuck right now, so admins find problems before customers do.
--   * ready orders with no driver for too long (dispatch not picking them up)
--   * orders the restaurant hasn't accepted (still pending) for too long
--   * card/stripe orders whose payment never completed but aren't cancelled
--   * drivers who are online/available but carrying no active order (idle)
-- Read-only, admin-gated. Returns one jsonb object with a list per category
-- plus a counts summary for the dashboard header.

CREATE OR REPLACE FUNCTION public.admin_stuck_operations(
  p_ready_minutes   int DEFAULT 10,
  p_pending_minutes int DEFAULT 8,
  p_payment_minutes int DEFAULT 10
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_ready    jsonb;
  v_pending  jsonb;
  v_payment  jsonb;
  v_idle     jsonb;
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT COALESCE(jsonb_agg(x ORDER BY mins DESC), '[]'::jsonb) INTO v_ready
  FROM (
    SELECT jsonb_build_object(
             'order_id', o.id,
             'restaurant', COALESCE(r.name, '—'),
             'delivery_fee', o.delivery_fee,
             'minutes', round(EXTRACT(EPOCH FROM (now() - COALESCE(o.ready_at, o.ordered_at, o.created_at))) / 60)::int
           ) AS x,
           EXTRACT(EPOCH FROM (now() - COALESCE(o.ready_at, o.ordered_at, o.created_at))) / 60 AS mins
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    WHERE o.status = 'ready'
      AND o.driver_id IS NULL
      AND o.order_group_id IS NULL
      AND COALESCE(o.ready_at, o.ordered_at, o.created_at) < now() - make_interval(mins => p_ready_minutes)
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY mins DESC), '[]'::jsonb) INTO v_pending
  FROM (
    SELECT jsonb_build_object(
             'order_id', o.id,
             'restaurant', COALESCE(r.name, '—'),
             'total', o.total_amount,
             'minutes', round(EXTRACT(EPOCH FROM (now() - COALESCE(o.ordered_at, o.created_at))) / 60)::int
           ) AS x,
           EXTRACT(EPOCH FROM (now() - COALESCE(o.ordered_at, o.created_at))) / 60 AS mins
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    WHERE o.status = 'pending'
      AND COALESCE(o.ordered_at, o.created_at) < now() - make_interval(mins => p_pending_minutes)
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY mins DESC), '[]'::jsonb) INTO v_payment
  FROM (
    SELECT jsonb_build_object(
             'order_id', o.id,
             'restaurant', COALESCE(r.name, '—'),
             'total', o.total_amount,
             'payment_method', o.payment_method,
             'payment_status', COALESCE(o.payment_status, '—'),
             'minutes', round(EXTRACT(EPOCH FROM (now() - COALESCE(o.ordered_at, o.created_at))) / 60)::int
           ) AS x,
           EXTRACT(EPOCH FROM (now() - COALESCE(o.ordered_at, o.created_at))) / 60 AS mins
    FROM orders o
    LEFT JOIN restaurants r ON r.id = o.restaurant_id
    WHERE o.payment_method = ANY (ARRAY['stripe', 'card'])
      AND COALESCE(o.payment_status, '') <> 'completed'
      AND o.status NOT IN ('cancelled', 'delivered', 'draft')
      AND COALESCE(o.ordered_at, o.created_at) < now() - make_interval(mins => p_payment_minutes)
  ) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY name), '[]'::jsonb) INTO v_idle
  FROM (
    SELECT jsonb_build_object(
             'driver_id', d.id,
             'name', COALESCE(NULLIF(trim(u.name), ''), 'Driver'),
             'phone', u.phone
           ) AS x,
           COALESCE(NULLIF(trim(u.name), ''), 'Driver') AS name
    FROM drivers d
    JOIN users u ON u.id = d.user_id
    WHERE d.is_available = true
      AND NOT EXISTS (
        SELECT 1 FROM orders o
        WHERE o.driver_id = d.id
          AND o.status NOT IN ('delivered', 'cancelled')
      )
  ) s;

  RETURN jsonb_build_object(
    'ready_unassigned', v_ready,
    'pending_unaccepted', v_pending,
    'failed_payments', v_payment,
    'idle_online_drivers', v_idle,
    'counts', jsonb_build_object(
      'ready_unassigned', jsonb_array_length(v_ready),
      'pending_unaccepted', jsonb_array_length(v_pending),
      'failed_payments', jsonb_array_length(v_payment),
      'idle_online_drivers', jsonb_array_length(v_idle)
    ),
    'generated_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_stuck_operations(int, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_stuck_operations(int, int, int) TO authenticated;

NOTIFY pgrst, 'reload schema';
