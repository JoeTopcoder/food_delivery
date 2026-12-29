-- ============================================================================
-- HotBite Rides — Phase 8: admin tools (RPCs).
-- Every function is is_admin()-gated (role=admin AND aal2). The master switch,
-- the per-area flags, the 2nd-admin fare-rule approval, and driver compliance
-- review all live here so launch is a deliberate, audited, two-person action.
-- ============================================================================

-- ── overview snapshot ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_rides_overview()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v jsonb;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  SELECT jsonb_build_object(
    'service_enabled', COALESCE((SELECT value FROM public.app_config WHERE key='service_rides_enabled'),'false'),
    'settings', (SELECT to_jsonb(s) FROM public.ride_settings s WHERE id=1),
    'area_flags', COALESCE((SELECT jsonb_agg(to_jsonb(f) ORDER BY f.area_id, f.ride_type) FROM public.ride_area_flags f),'[]'::jsonb),
    'fare_rules', COALESCE((SELECT jsonb_agg(jsonb_build_object(
        'id',r.id,'area_id',r.area_id,'vehicle_class',r.vehicle_class,'base_cents',r.base_cents,
        'per_km_cents',r.per_km_cents,'floor_percent',r.floor_percent,'is_active',r.is_active,
        'created_by',r.created_by,'approved_by',r.approved_by,'approved_at',r.approved_at) ORDER BY r.area_id)
      FROM public.fare_rules r),'[]'::jsonb),
    'pending_docs', (SELECT count(*) FROM public.driver_documents WHERE status='pending'),
    'pending_taxi_profiles', (SELECT count(*) FROM public.taxi_driver_profiles WHERE ride_approval_status='pending')
  ) INTO v;
  RETURN v;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_rides_overview() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_rides_overview() TO authenticated;

-- ── master switch ───────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_set_ride_service_enabled(p_on boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  INSERT INTO public.app_config(key, value) VALUES ('service_rides_enabled', CASE WHEN p_on THEN 'true' ELSE 'false' END)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_set_ride_service_enabled(boolean) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_ride_service_enabled(boolean) TO authenticated;

-- ── per-area / per-type flag ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_set_ride_area_flag(p_area text, p_ride_type text, p_enabled boolean, p_cash boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  UPDATE public.ride_area_flags
    SET enabled = p_enabled, cash_enabled = COALESCE(p_cash, cash_enabled), updated_at = now()
    WHERE area_id = p_area AND ride_type = p_ride_type;
  IF NOT FOUND THEN RAISE EXCEPTION 'flag_not_found'; END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_set_ride_area_flag(text,text,boolean,boolean) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_ride_area_flag(text,text,boolean,boolean) TO authenticated;

-- ── 2nd-admin fare-rule approval (approver must differ from creator) ────────
CREATE OR REPLACE FUNCTION public.admin_approve_fare_rule(p_rule_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_rule public.fare_rules%ROWTYPE; v_uid uuid := auth.uid();
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  SELECT * INTO v_rule FROM public.fare_rules WHERE id = p_rule_id FOR UPDATE;
  IF v_rule.id IS NULL THEN RAISE EXCEPTION 'rule_not_found'; END IF;
  IF v_rule.is_active THEN RAISE EXCEPTION 'already_active'; END IF;
  IF v_rule.created_by IS NULL THEN RAISE EXCEPTION 'rule_has_no_creator'; END IF;
  IF v_rule.created_by = v_uid THEN RAISE EXCEPTION 'needs_second_admin'; END IF;
  IF v_rule.floor_percent IS NULL THEN RAISE EXCEPTION 'floor_not_set'; END IF;

  -- Only one active rule per area+class: retire the others.
  UPDATE public.fare_rules SET is_active = false
    WHERE area_id = v_rule.area_id AND vehicle_class = v_rule.vehicle_class AND id <> p_rule_id AND is_active;

  UPDATE public.fare_rules
    SET is_active = true, approved_by = v_uid, approved_at = now()
    WHERE id = p_rule_id;

  INSERT INTO public.fare_rule_audit(fare_rule_id, action, actor_id, detail)
    VALUES (p_rule_id, 'approved', v_uid, jsonb_build_object('area', v_rule.area_id, 'class', v_rule.vehicle_class));
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_approve_fare_rule(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_approve_fare_rule(uuid) TO authenticated;

-- ── deactivate a fare rule (e.g. to pause an area) ──────────────────────────
CREATE OR REPLACE FUNCTION public.admin_deactivate_fare_rule(p_rule_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  UPDATE public.fare_rules SET is_active = false WHERE id = p_rule_id AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'rule_not_active'; END IF;
  INSERT INTO public.fare_rule_audit(fare_rule_id, action, actor_id) VALUES (p_rule_id, 'deactivated', v_uid);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_deactivate_fare_rule(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_deactivate_fare_rule(uuid) TO authenticated;

-- ── driver document review ──────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.admin_review_driver_document(p_doc_id uuid, p_approve boolean, p_note text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  UPDATE public.driver_documents
    SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        reviewer_id = v_uid, reviewed_at = now(), review_note = p_note
    WHERE id = p_doc_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'document_not_found'; END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_review_driver_document(uuid,boolean,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_driver_document(uuid,boolean,text) TO authenticated;

-- ── taxi-driver ride approval (final gate after docs are in) ────────────────
CREATE OR REPLACE FUNCTION public.admin_set_taxi_approval(p_driver_id uuid, p_status text, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'not_admin'; END IF;
  IF p_status NOT IN ('approved','pending','suspended','rejected') THEN RAISE EXCEPTION 'bad_status'; END IF;
  UPDATE public.taxi_driver_profiles
    SET ride_approval_status = p_status,
        approved_by = CASE WHEN p_status='approved' THEN v_uid ELSE approved_by END,
        approved_at = CASE WHEN p_status='approved' THEN now() ELSE approved_at END,
        suspended_reason = CASE WHEN p_status IN ('suspended','rejected') THEN p_reason ELSE NULL END,
        updated_at = now()
    WHERE driver_id = p_driver_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'taxi_profile_not_found'; END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_set_taxi_approval(uuid,text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_taxi_approval(uuid,text,text) TO authenticated;

NOTIFY pgrst, 'reload schema';
