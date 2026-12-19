-- Admin Float Management: list drivers carrying a cash float and let an admin
-- adjust it (writes the driver_float_transactions ledger via the existing
-- balance logic). Both RPCs are admin-gated.

-- List drivers with a non-zero cash float (most significant first).
CREATE OR REPLACE FUNCTION public.admin_list_driver_floats()
RETURNS TABLE(
  driver_id uuid,
  name text,
  phone text,
  email text,
  cash_float numeric,
  last_change_at timestamptz
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin access required';
  END IF;
  RETURN QUERY
  SELECT d.id,
         COALESCE(NULLIF(u.name,''), u.email, 'Driver') AS name,
         u.phone,
         u.email,
         ROUND(COALESCE(d.cash_float,0)::numeric, 2) AS cash_float,
         (SELECT max(ft.created_at) FROM driver_float_transactions ft WHERE ft.driver_id = d.id)
  FROM drivers d
  LEFT JOIN users u ON u.id = d.id
  WHERE COALESCE(d.cash_float,0) <> 0
  ORDER BY abs(COALESCE(d.cash_float,0)) DESC, name;
END;
$$;

-- Admin adjustment: add (positive) or deduct (negative) float, logged with a note.
CREATE OR REPLACE FUNCTION public.admin_adjust_driver_float(
  p_driver_id uuid,
  p_amount numeric,
  p_note text DEFAULT NULL
) RETURNS double precision
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE
  v_new double precision;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin access required';
  END IF;
  IF p_amount IS NULL OR p_amount = 0 THEN
    RAISE EXCEPTION 'Adjustment amount must be non-zero';
  END IF;
  v_new := public.apply_driver_float_change(
    p_driver_id, p_amount, 'admin_adjustment', NULL,
    COALESCE(NULLIF(p_note,''), 'Admin float adjustment'));
  RETURN v_new;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_driver_floats() FROM anon, public;
REVOKE ALL ON FUNCTION public.admin_adjust_driver_float(uuid, numeric, text) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.admin_list_driver_floats() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_adjust_driver_float(uuid, numeric, text) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
