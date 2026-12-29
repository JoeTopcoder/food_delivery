-- Let a customer choose which saved health card to use when submitting a
-- prescription, and surface that card's info to the reviewing pharmacist.
ALTER TABLE pharmacy_prescriptions
  ADD COLUMN IF NOT EXISTS insurance_id uuid REFERENCES pharmacy_patient_insurance(id);

CREATE OR REPLACE FUNCTION public.pharmacy_prescription_detail(p_prescription_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE r public.pharmacy_prescriptions; v_patient jsonb; v_docs jsonb; v_ins jsonb;
BEGIN
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF NOT (r.customer_id = auth.uid()
          OR (r.pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(r.pharmacy_id))
          OR public.is_admin()) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  SELECT to_jsonb(p) INTO v_patient FROM (
    SELECT full_name, date_of_birth, relationship, contact_phone
    FROM public.pharmacy_patient_profiles WHERE id = r.patient_id) p;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', d.id, 'page_no', d.page_no,
           'content_type', d.content_type) ORDER BY d.page_no), '[]'::jsonb)
    INTO v_docs FROM public.pharmacy_prescription_documents d
   WHERE d.prescription_id = p_prescription_id;
  -- Chosen health card (provider + member number) for the pharmacist.
  IF r.insurance_id IS NOT NULL THEN
    SELECT jsonb_build_object(
             'provider', pr.name,
             'kind', pr.kind,
             'member_no', pi.member_no,
             'has_front', (pi.front_image_path IS NOT NULL),
             'has_back', (pi.back_image_path IS NOT NULL))
      INTO v_ins
      FROM public.pharmacy_patient_insurance pi
      LEFT JOIN public.pharmacy_insurance_providers pr ON pr.id = pi.provider_id
     WHERE pi.id = r.insurance_id;
  END IF;
  RETURN jsonb_build_object(
    'id', r.id,
    'reference_no', r.reference_no,
    'status', r.status,
    'customer_id', r.customer_id,
    'delivery_address', r.delivery_address,
    'submitted_at', r.submitted_at,
    'patient_attested', r.patient_attested,
    'reject_reason', r.reject_reason,
    'allergies', r.allergies,
    'current_medications', r.current_medications,
    'insurance', v_ins,
    'patient', v_patient,
    'documents', v_docs);
END; $function$;

NOTIFY pgrst, 'reload schema';
