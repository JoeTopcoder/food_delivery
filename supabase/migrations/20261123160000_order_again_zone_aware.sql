-- Zone-gate "Order Again" too: don't resurface a past restaurant that is
-- outside the customer's current delivery zone (they can't order from it now).
CREATE OR REPLACE FUNCTION public.get_order_again(p_limit integer DEFAULT 8)
RETURNS TABLE(order_id uuid, restaurant_id uuid, group_key text, times_ordered bigint, last_ordered_at timestamp with time zone)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  WITH mine AS (
    SELECT o.id, o.restaurant_id, COALESCE(o.ordered_at, o.created_at) AS at,
      COALESCE(NULLIF('c:' || COALESCE(r.chain_id::text, ''), 'c:'), o.restaurant_id::text) AS gkey
    FROM orders o
    JOIN restaurants r ON r.id = o.restaurant_id
    WHERE o.user_id = auth.uid()
      AND o.status IN ('delivered', 'completed')
      AND r.store_type <> 'grocery'
      AND public.restaurant_in_user_zone(o.restaurant_id, auth.uid())  -- zone gate
  ),
  grouped AS (
    SELECT gkey,
      (array_agg(id ORDER BY at DESC))[1]            AS order_id,
      (array_agg(restaurant_id ORDER BY at DESC))[1] AS restaurant_id,
      count(*)                                       AS times_ordered,
      max(at)                                        AS last_ordered_at
    FROM mine GROUP BY gkey
  )
  SELECT order_id, restaurant_id, gkey, times_ordered, last_ordered_at
  FROM grouped
  ORDER BY times_ordered DESC, last_ordered_at DESC
  LIMIT GREATEST(p_limit, 0);
$function$;

NOTIFY pgrst, 'reload schema';
