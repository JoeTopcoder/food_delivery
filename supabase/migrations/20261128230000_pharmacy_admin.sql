-- ============================================================================
-- HotBite Pharmacy — Phase 7 admin support.
--
-- pharmacy_admin_overview: operational + financial KPIs for the admin dashboard
-- (counts + cents totals from the ledger). Admin only. pharmacy_admin_set_status
-- / _set_credential_status: audited status changes (admin RLS already allows
-- direct writes, but these add an audit trail and validate the target state).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.pharmacy_admin_overview()
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v jsonb;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE='42501'; END IF;
  SELECT jsonb_build_object(
    'pharmacies_total',     (SELECT count(*) FROM public.pharmacies),
    'pharmacies_active',    (SELECT count(*) FROM public.pharmacies WHERE verification_status='approved' AND is_active),
    'pharmacies_pending',   (SELECT count(*) FROM public.pharmacies WHERE verification_status IN ('pending','in_review')),
    'pharmacists_verified', (SELECT count(*) FROM public.pharmacist_credentials WHERE verification_status='approved'),
    'credentials_pending',  (SELECT count(*) FROM public.pharmacist_credentials WHERE verification_status IN ('pending','in_review')),
    'rx_today',             (SELECT count(*) FROM public.pharmacy_prescriptions WHERE submitted_at::date = current_date),
    'rx_awaiting_review',   (SELECT count(*) FROM public.pharmacy_prescriptions WHERE status IN ('submitted','under_review','verification_pending')),
    'orders_paid',          (SELECT count(*) FROM public.pharmacy_orders WHERE payment_status='paid'),
    'orders_delivered',     (SELECT count(*) FROM public.pharmacy_orders WHERE status='delivered'),
    'orders_failed',        (SELECT count(*) FROM public.pharmacy_orders WHERE status IN ('delivery_failed','returned')),
    'gmv_cents',            (SELECT COALESCE(sum(amount_cents),0) FROM public.pharmacy_financial_ledger WHERE account='gmv'),
    'pharmacy_payable_cents',(SELECT COALESCE(sum(amount_cents),0) FROM public.pharmacy_financial_ledger WHERE account='pharmacy_payable'),
    'driver_payable_cents', (SELECT COALESCE(sum(amount_cents),0) FROM public.pharmacy_financial_ledger WHERE account='driver_payable'),
    'hotbite_revenue_cents',(SELECT COALESCE(sum(amount_cents),0) FROM public.pharmacy_financial_ledger WHERE account='hotbite_revenue')
  ) INTO v;
  RETURN v;
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_admin_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_admin_overview() TO authenticated;

-- Admin: set a pharmacy's verification/active status (audited).
CREATE OR REPLACE FUNCTION public.pharmacy_admin_set_status(
  p_pharmacy uuid, p_status text, p_active boolean DEFAULT NULL)
RETURNS public.pharmacies
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE r public.pharmacies;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE='42501'; END IF;
  IF p_status NOT IN ('pending','in_review','approved','suspended','rejected') THEN
    RAISE EXCEPTION 'bad_status' USING ERRCODE='22023';
  END IF;
  UPDATE public.pharmacies
     SET verification_status = p_status,
         is_active = COALESCE(p_active, is_active),
         updated_at = now()
   WHERE id = p_pharmacy RETURNING * INTO r;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;
  PERFORM public.pharmacy_audit('pharmacy.status.'||p_status,'pharmacy', p_pharmacy, p_pharmacy, 'admin', 'success', NULL);
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_admin_set_status(uuid,text,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_admin_set_status(uuid,text,boolean) TO authenticated;

-- Admin: verify/reject a pharmacist credential (audited).
CREATE OR REPLACE FUNCTION public.pharmacy_admin_set_credential_status(
  p_credential uuid, p_status text, p_reason text DEFAULT NULL)
RETURNS public.pharmacist_credentials
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE r public.pharmacist_credentials;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE='42501'; END IF;
  IF p_status NOT IN ('pending','in_review','approved','rejected','expired','revoked') THEN
    RAISE EXCEPTION 'bad_status' USING ERRCODE='22023';
  END IF;
  UPDATE public.pharmacist_credentials
     SET verification_status = p_status, review_reason = p_reason,
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   WHERE id = p_credential RETURNING * INTO r;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;
  PERFORM public.pharmacy_audit('credential.'||p_status,'credential', p_credential, r.pharmacy_id, 'admin', 'success', NULL);
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_admin_set_credential_status(uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_admin_set_credential_status(uuid,text,text) TO authenticated;

-- Admin: flip a pharmacy_* feature flag (app_config) + mirror pharmacy_settings.enabled.
CREATE OR REPLACE FUNCTION public.pharmacy_admin_set_flag(p_key text, p_on boolean)
RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE='42501'; END IF;
  IF p_key NOT LIKE 'pharmacy\_%' AND p_key <> 'service_pharmacy_enabled' THEN
    RAISE EXCEPTION 'bad_flag' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.app_config (key, value) VALUES (p_key, CASE WHEN p_on THEN 'true' ELSE 'false' END)
  ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;
  IF p_key = 'pharmacy_enabled' THEN
    UPDATE public.pharmacy_settings SET enabled = p_on, updated_at = now(), updated_by = auth.uid() WHERE id = 1;
  END IF;
  PERFORM public.pharmacy_audit('flag.'||p_key, 'flag', NULL, NULL, 'admin', 'success',
          jsonb_build_object('on', p_on));
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_admin_set_flag(text,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_admin_set_flag(text,boolean) TO authenticated;

NOTIFY pgrst, 'reload schema';
