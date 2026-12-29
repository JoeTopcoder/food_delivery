-- Admin operational oversight for the pharmacy vertical: orders, prescriptions,
-- returns/incidents and OTC products. All functions are SECURITY DEFINER and
-- hard-gated on is_admin() (which itself requires role=admin + aal2/2FA), so no
-- caller-supplied id can act as anyone. "Safe actions" only — no money movement.
-- Money (refunds) stays on the existing audited pharmacy refund path.

-- ── Orders ────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION pharmacy_admin_orders(
  p_status text DEFAULT NULL,
  p_limit  int  DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v FROM (
    SELECT o.id, o.reference_no, o.order_kind, o.status, o.payment_status,
           o.total_cents, o.delivery_cents, o.service_fee_cents, o.medication_cents,
           o.currency, o.delivery_address, o.placed_at, o.delivered_at, o.scheduled_for,
           o.cancel_reason,
           ph.business_name AS pharmacy_name,
           cu.name     AS customer_name
    FROM pharmacy_orders o
    LEFT JOIN pharmacies ph ON ph.id = o.pharmacy_id
    LEFT JOIN users cu      ON cu.id = o.customer_id
    WHERE (p_status IS NULL OR o.status = p_status)
    ORDER BY o.placed_at DESC NULLS LAST
    LIMIT greatest(1, least(coalesce(p_limit, 100), 300))
  ) t;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION pharmacy_admin_order_detail(p_order uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT jsonb_build_object(
    'order', (SELECT row_to_json(o) FROM (
        SELECT o.*, ph.business_name AS pharmacy_name, cu.name AS customer_name,
               cu.phone AS customer_phone
        FROM pharmacy_orders o
        LEFT JOIN pharmacies ph ON ph.id = o.pharmacy_id
        LEFT JOIN users cu ON cu.id = o.customer_id
        WHERE o.id = p_order) o),
    'items', (SELECT coalesce(jsonb_agg(row_to_json(i)), '[]'::jsonb)
              FROM pharmacy_order_items i WHERE i.order_id = p_order),
    'history', (SELECT coalesce(jsonb_agg(row_to_json(h) ORDER BY h.created_at), '[]'::jsonb)
              FROM pharmacy_order_status_history h WHERE h.order_id = p_order)
  ) INTO v;
  IF v->'order' IS NULL OR v->'order' = 'null'::jsonb THEN
    RAISE EXCEPTION 'Order not found';
  END IF;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION pharmacy_admin_set_order_status(
  p_order  uuid,
  p_status text,
  p_reason text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_prev text;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_status NOT IN ('awaiting_preparation','preparing','release_pending',
      'ready_for_pickup','driver_assigned','driver_arrived','picked_up',
      'in_transit','delivered','delivery_failed','return_required','returned',
      'cancelled') THEN
    RAISE EXCEPTION 'Invalid status %', p_status;
  END IF;
  SELECT status INTO v_prev FROM pharmacy_orders WHERE id = p_order;
  IF v_prev IS NULL THEN RAISE EXCEPTION 'Order not found'; END IF;

  UPDATE pharmacy_orders
     SET status = p_status,
         cancel_reason = CASE WHEN p_status = 'cancelled'
                              THEN coalesce(p_reason, cancel_reason) ELSE cancel_reason END,
         delivered_at = CASE WHEN p_status = 'delivered' THEN now() ELSE delivered_at END,
         updated_at = now()
   WHERE id = p_order;

  INSERT INTO pharmacy_order_status_history
    (order_id, prev_status, new_status, status_kind, actor_id, actor_role, reason)
  VALUES (p_order, v_prev, p_status, 'fulfilment', auth.uid(), 'admin', p_reason);
END;
$$;

-- ── Prescriptions ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION pharmacy_admin_prescriptions(
  p_status text DEFAULT NULL,
  p_limit  int  DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v FROM (
    SELECT r.id, r.reference_no, r.status, r.allergies, r.current_medications,
           r.delivery_address, r.submitted_at, r.created_at, r.reject_reason,
           ph.business_name AS pharmacy_name,
           cu.name     AS customer_name,
           (SELECT count(*) FROM pharmacy_prescription_documents d
              WHERE d.prescription_id = r.id) AS doc_count,
           (SELECT count(*) FROM pharmacy_quotes q
              WHERE q.prescription_id = r.id) AS quote_count
    FROM pharmacy_prescriptions r
    LEFT JOIN pharmacies ph ON ph.id = r.pharmacy_id
    LEFT JOIN users cu      ON cu.id = r.customer_id
    WHERE r.status <> 'draft'
      AND (p_status IS NULL OR r.status = p_status)
    ORDER BY coalesce(r.submitted_at, r.created_at) DESC
    LIMIT greatest(1, least(coalesce(p_limit, 100), 300))
  ) t;
  RETURN v;
END;
$$;

-- ── Returns / incidents ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION pharmacy_admin_returns(
  p_status text DEFAULT NULL,
  p_limit  int  DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v FROM (
    SELECT ic.id, ic.incident_type, ic.severity, ic.description, ic.status,
           ic.created_at, ic.resolved_at, ic.order_id,
           ph.business_name AS pharmacy_name,
           o.reference_no   AS order_reference,
           ru.name     AS reporter_name
    FROM pharmacy_incidents ic
    LEFT JOIN pharmacies ph      ON ph.id = ic.pharmacy_id
    LEFT JOIN pharmacy_orders o  ON o.id = ic.order_id
    LEFT JOIN users ru           ON ru.id = ic.reported_by
    WHERE (p_status IS NULL OR ic.status = p_status)
    ORDER BY ic.created_at DESC
    LIMIT greatest(1, least(coalesce(p_limit, 100), 300))
  ) t;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION pharmacy_admin_resolve_incident(
  p_incident uuid,
  p_status   text
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_status NOT IN ('open','investigating','resolved','closed') THEN
    RAISE EXCEPTION 'Invalid status %', p_status;
  END IF;
  UPDATE pharmacy_incidents
     SET status = p_status,
         resolved_at = CASE WHEN p_status IN ('resolved','closed') THEN now() ELSE NULL END
   WHERE id = p_incident;
  IF NOT FOUND THEN RAISE EXCEPTION 'Incident not found'; END IF;
END;
$$;

-- ── OTC products ──────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION pharmacy_admin_otc_products(
  p_query text DEFAULT NULL,
  p_limit int  DEFAULT 200
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v FROM (
    SELECT pr.id, pr.name, pr.category, pr.classification, pr.price_cents,
           pr.stock_qty, pr.is_active, pr.age_restricted, pr.image_url,
           ph.business_name AS pharmacy_name
    FROM pharmacy_otc_products pr
    LEFT JOIN pharmacies ph ON ph.id = pr.pharmacy_id
    WHERE (p_query IS NULL OR p_query = ''
           OR pr.name ILIKE '%'||p_query||'%'
           OR pr.category ILIKE '%'||p_query||'%'
           OR ph.business_name ILIKE '%'||p_query||'%')
    ORDER BY pr.is_active DESC, pr.name
    LIMIT greatest(1, least(coalesce(p_limit, 200), 500))
  ) t;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION pharmacy_admin_set_otc_active(
  p_product uuid,
  p_active  boolean
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  UPDATE pharmacy_otc_products
     SET is_active = p_active, updated_at = now()
   WHERE id = p_product;
  IF NOT FOUND THEN RAISE EXCEPTION 'Product not found'; END IF;
END;
$$;

REVOKE ALL ON FUNCTION pharmacy_admin_orders(text,int)            FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_order_detail(uuid)          FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_set_order_status(uuid,text,text) FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_prescriptions(text,int)     FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_returns(text,int)           FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_resolve_incident(uuid,text) FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_otc_products(text,int)      FROM public, anon;
REVOKE ALL ON FUNCTION pharmacy_admin_set_otc_active(uuid,boolean) FROM public, anon;

GRANT EXECUTE ON FUNCTION pharmacy_admin_orders(text,int)            TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_order_detail(uuid)          TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_set_order_status(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_prescriptions(text,int)     TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_returns(text,int)           TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_resolve_incident(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_otc_products(text,int)      TO authenticated;
GRANT EXECUTE ON FUNCTION pharmacy_admin_set_otc_active(uuid,boolean) TO authenticated;

NOTIFY pgrst, 'reload schema';
