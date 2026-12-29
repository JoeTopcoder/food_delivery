-- Customer "Request a return" for a pharmacy order. A customer can only open a
-- return against their OWN order; the request lands as a pharmacy_incidents row
-- the pharmacy/admin already reads. SECURITY DEFINER but pinned to auth.uid().

CREATE OR REPLACE FUNCTION request_pharmacy_return(
  p_order_id uuid,
  p_reason   text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid       uuid := auth.uid();
  v_pharmacy  uuid;
  v_owner     uuid;
  v_incident  uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not signed in';
  END IF;
  IF coalesce(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'A reason is required';
  END IF;

  SELECT customer_id, pharmacy_id INTO v_owner, v_pharmacy
  FROM pharmacy_orders WHERE id = p_order_id;

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'Order not found';
  END IF;
  IF v_owner <> v_uid THEN
    RAISE EXCEPTION 'Not your order';
  END IF;

  INSERT INTO pharmacy_incidents (
    order_id, pharmacy_id, incident_type, severity, description, status, reported_by
  ) VALUES (
    p_order_id, v_pharmacy, 'customer_return_request', 'medium',
    btrim(p_reason), 'open', v_uid
  )
  RETURNING id INTO v_incident;

  RETURN v_incident;
END;
$$;

GRANT EXECUTE ON FUNCTION request_pharmacy_return(uuid, text) TO authenticated;

-- Let a customer read back the return requests THEY reported (status tracking).
DROP POLICY IF EXISTS pharmacy_incidents_reporter_read ON pharmacy_incidents;
CREATE POLICY pharmacy_incidents_reporter_read ON pharmacy_incidents
  FOR SELECT TO authenticated
  USING (reported_by = auth.uid());

NOTIFY pgrst, 'reload schema';
