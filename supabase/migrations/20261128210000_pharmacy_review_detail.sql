-- ============================================================================
-- HotBite Pharmacy — Phase 4 support RPCs for the pharmacy-side app.
--
-- pharmacy_prescription_detail: returns a prescription plus the minimal patient
-- info a reviewing pharmacist legitimately needs (name, DOB, relationship) and
-- its document list, WITHOUT broadening the customer-only RLS on
-- pharmacy_patient_profiles. Authorized to the owning customer, the managing
-- pharmacy (owner/active staff) or admin. SECURITY DEFINER, pinned to auth.uid().
--
-- my_pharmacies: the pharmacies the caller owns or actively staffs (convenience
-- for the dashboard; RLS already allows reading these, this just scopes them).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.pharmacy_prescription_detail(p_prescription_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE r public.pharmacy_prescriptions; v_patient jsonb; v_docs jsonb;
BEGIN
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF NOT (r.customer_id = auth.uid()
          OR (r.pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(r.pharmacy_id))
          OR public.is_admin()) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;

  SELECT to_jsonb(p) INTO v_patient
  FROM (SELECT full_name, date_of_birth, relationship, contact_phone
        FROM public.pharmacy_patient_profiles WHERE id = r.patient_id) p;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', d.id, 'page_no', d.page_no,
                                               'content_type', d.content_type)
                            ORDER BY d.page_no), '[]'::jsonb)
    INTO v_docs
  FROM public.pharmacy_prescription_documents d WHERE d.prescription_id = p_prescription_id;

  RETURN jsonb_build_object(
    'id', r.id, 'reference_no', r.reference_no, 'status', r.status,
    'delivery_address', r.delivery_address, 'submitted_at', r.submitted_at,
    'patient_attested', r.patient_attested, 'reject_reason', r.reject_reason,
    'patient', v_patient, 'documents', v_docs);
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_prescription_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_prescription_detail(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.my_pharmacies()
RETURNS SETOF public.pharmacies
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.* FROM public.pharmacies p
  WHERE p.owner_id = auth.uid()
     OR EXISTS (SELECT 1 FROM public.pharmacy_staff s
                WHERE s.pharmacy_id = p.id AND s.user_id = auth.uid() AND s.is_active = true)
  ORDER BY p.business_name;
$$;
REVOKE ALL ON FUNCTION public.my_pharmacies() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_pharmacies() TO authenticated;

NOTIFY pgrst, 'reload schema';
