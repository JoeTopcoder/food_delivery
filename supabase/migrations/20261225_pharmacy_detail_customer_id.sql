-- Expose customer_id (account user) + patient contact_phone passthrough from the
-- prescription detail RPC so the pharmacist console can place an in-app call to the
-- customer during review. Additive only; same authorization guard as before.
CREATE OR REPLACE FUNCTION public.pharmacy_prescription_detail(p_prescription_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE r public.pharmacy_prescriptions; v_patient jsonb; v_docs jsonb;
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
  RETURN jsonb_build_object(
    'id', r.id,
    'reference_no', r.reference_no,
    'status', r.status,
    'customer_id', r.customer_id,
    'delivery_address', r.delivery_address,
    'submitted_at', r.submitted_at,
    'patient_attested', r.patient_attested,
    'reject_reason', r.reject_reason,
    'patient', v_patient,
    'documents', v_docs);
END; $function$;

NOTIFY pgrst, 'reload schema';
