-- Review queue WITH the patient name, for the pharmacist console.
-- SECURITY DEFINER so the pharmacist can read the patient display name for
-- prescriptions at a pharmacy they manage (PHI they are already entitled to in
-- the detail view) without broadening RLS on pharmacy_patient_profiles.
CREATE OR REPLACE FUNCTION public.pharmacy_review_queue(p_pharmacy uuid)
RETURNS TABLE (
  id uuid,
  reference_no text,
  status text,
  submitted_at timestamptz,
  patient_name text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT rx.id, rx.reference_no, rx.status, rx.submitted_at,
         pp.full_name AS patient_name
  FROM public.pharmacy_prescriptions rx
  LEFT JOIN public.pharmacy_patient_profiles pp ON pp.id = rx.patient_id
  WHERE rx.pharmacy_id = p_pharmacy
    AND public.can_manage_pharmacy(p_pharmacy)
    AND rx.status IN ('submitted','under_review','info_required',
                      'verification_pending','verified','quotation_issued')
  ORDER BY rx.submitted_at ASC;
$$;

REVOKE ALL ON FUNCTION public.pharmacy_review_queue(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_review_queue(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
