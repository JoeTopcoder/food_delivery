-- Super-admin "Top Customers" — ranked by total spend on delivered/completed
-- orders, with order count and last-order date.
CREATE OR REPLACE FUNCTION public.admin_top_customers(p_limit integer DEFAULT 25)
RETURNS TABLE(user_id uuid, name text, email text, phone text,
  orders_count bigint, total_spent numeric, last_order timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NOT public.current_user_is_super_admin() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT u.id, u.name, u.email, u.phone,
         count(o.id)::bigint,
         round(coalesce(sum(o.total_amount),0)::numeric, 2),
         max(o.ordered_at)
  FROM public.users u
  JOIN public.orders o ON o.user_id = u.id
  WHERE o.status IN ('delivered','completed')
    AND COALESCE(u.role,'customer') IN ('customer','user')
  GROUP BY u.id, u.name, u.email, u.phone
  ORDER BY round(coalesce(sum(o.total_amount),0)::numeric, 2) DESC,
           count(o.id) DESC
  LIMIT GREATEST(p_limit, 1);
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_top_customers(integer) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_top_customers(integer) TO authenticated;
NOTIFY pgrst, 'reload schema';
