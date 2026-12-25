-- Seed a verified pharmacist for Yor Pharmacy so the pharmacist side is usable.
-- is_verified_pharmacist() requires BOTH an active pharmacy_staff row (role in
-- pharmacist/owner/manager) AND an 'approved' pharmacist_credentials row.
-- Owner = admin user 3efc2c8f-... (same account that owns the pharmacy). Idempotent.
DO $$
DECLARE
  v_pharm uuid := (SELECT id FROM public.pharmacies WHERE business_name = 'Yor Pharmacy' LIMIT 1);
  v_owner uuid := (SELECT owner_id FROM public.pharmacies WHERE business_name = 'Yor Pharmacy' LIMIT 1);
BEGIN
  IF v_pharm IS NULL OR v_owner IS NULL THEN
    RAISE NOTICE 'Yor Pharmacy not found; nothing seeded';
    RETURN;
  END IF;

  -- Active owner staff row
  IF NOT EXISTS (SELECT 1 FROM public.pharmacy_staff
                 WHERE pharmacy_id = v_pharm AND user_id = v_owner) THEN
    INSERT INTO public.pharmacy_staff (pharmacy_id, user_id, role, is_active)
    VALUES (v_pharm, v_owner, 'owner', true);
  ELSE
    UPDATE public.pharmacy_staff
       SET role = 'owner', is_active = true
     WHERE pharmacy_id = v_pharm AND user_id = v_owner;
  END IF;

  -- Approved pharmacist credential (1-year validity)
  IF NOT EXISTS (SELECT 1 FROM public.pharmacist_credentials
                 WHERE pharmacy_id = v_pharm AND user_id = v_owner) THEN
    INSERT INTO public.pharmacist_credentials
      (pharmacy_id, user_id, registration_no, expires_on, verification_status,
       reviewed_by, reviewed_at)
    VALUES (v_pharm, v_owner, 'PCJ-YOR-0001', current_date + INTERVAL '365 days',
            'approved', v_owner, now());
  ELSE
    UPDATE public.pharmacist_credentials
       SET verification_status = 'approved',
           expires_on = GREATEST(COALESCE(expires_on, current_date), current_date + INTERVAL '365 days'),
           reviewed_by = v_owner, reviewed_at = now(), updated_at = now()
     WHERE pharmacy_id = v_pharm AND user_id = v_owner;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
