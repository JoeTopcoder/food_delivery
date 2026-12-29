-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║ PHARMACIST SHIFT CONTROL — PHASE 2/3: SECURITY GATE + BACKEND FUNCTIONS   ║
-- ║ All SECURITY DEFINER, search_path pinned, identity from auth.uid() only.  ║
-- ║ Typed results (jsonb {ok,code,...}); attempts persist even on refusal.    ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- ── PIN hashing (bcrypt via pgcrypto); private, unreachable by app roles ──────
CREATE OR REPLACE FUNCTION private.hash_pin(p_pin text)
 RETURNS text LANGUAGE sql VOLATILE SECURITY DEFINER
 SET search_path = private, extensions, public
AS $$ SELECT extensions.crypt(p_pin, extensions.gen_salt('bf', 10)); $$;
REVOKE ALL ON FUNCTION private.hash_pin(text) FROM public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.pin_matches(p_hash text, p_pin text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path = private, extensions, public
AS $$ SELECT p_hash IS NOT NULL AND p_hash = extensions.crypt(p_pin, p_hash); $$;
REVOKE ALL ON FUNCTION private.pin_matches(text, text) FROM public, anon, authenticated;

-- A PIN is weak if: wrong length, non-digit, all-same, strictly ascending or
-- descending runs, or a known-common value.
CREATE OR REPLACE FUNCTION private.pin_is_weak(p_pin text)
 RETURNS boolean LANGUAGE plpgsql IMMUTABLE
 SET search_path = private, public
AS $$
DECLARE asc_ok boolean := true; desc_ok boolean := true; i int;
BEGIN
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN RETURN true; END IF;
  IF p_pin ~ '^(.)\1{5}$' THEN RETURN true; END IF;                 -- all same
  IF p_pin IN ('123456','654321','012345','543210','111111','000000',
               '121212','123123','112233','102030','123321','159753') THEN RETURN true; END IF;
  FOR i IN 1..5 LOOP
    IF ascii(substr(p_pin,i+1,1)) <> ascii(substr(p_pin,i,1)) + 1 THEN asc_ok := false; END IF;
    IF ascii(substr(p_pin,i+1,1)) <> ascii(substr(p_pin,i,1)) - 1 THEN desc_ok := false; END IF;
  END LOOP;
  RETURN asc_ok OR desc_ok;
END $$;

-- ── Helper: is caller an owner/manager of this pharmacy (not a bare pharmacist)
CREATE OR REPLACE FUNCTION private.is_pharmacy_manager(p_pharmacy uuid)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path = private, public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.pharmacies p
                   WHERE p.id = p_pharmacy AND p.owner_id = auth.uid())
      OR EXISTS (SELECT 1 FROM public.pharmacy_staff s
                   WHERE s.pharmacy_id = p_pharmacy AND s.user_id = auth.uid()
                     AND s.is_active AND s.role IN ('owner','manager'));
$$;

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║ THE GATE — call inside every prescription write, in the same transaction. ║
-- ║ Raises (aborts the write) unless the caller has a valid, live shift.      ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
CREATE OR REPLACE FUNCTION public.assert_active_pharmacist_shift(p_pharmacy uuid)
 RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path = public, private
AS $$
DECLARE v_shift uuid; v_cred record; v_enforced boolean;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SHIFT_REQUIRED' USING ERRCODE='42501'; END IF;

  -- Staged rollout: if enforcement is off for this pharmacy, fall back to the
  -- existing verified-pharmacist gate so nothing breaks before go-live.
  SELECT shift_enforcement_enabled INTO v_enforced FROM public.pharmacies WHERE id = p_pharmacy;
  IF v_enforced IS NOT TRUE THEN
    IF public.is_verified_pharmacist(p_pharmacy) THEN RETURN NULL; END IF;
    RAISE EXCEPTION 'NOT_VERIFIED' USING ERRCODE='42501';
  END IF;

  -- Enforced: require an OPEN, non-expired shift for THIS pharmacy.
  SELECT id INTO v_shift FROM public.pharmacist_shifts
    WHERE pharmacist_user_id = auth.uid() AND pharmacy_id = p_pharmacy
      AND ended_at IS NULL AND expires_at > now()
    ORDER BY started_at DESC LIMIT 1;
  IF v_shift IS NULL THEN RAISE EXCEPTION 'SHIFT_REQUIRED' USING ERRCODE='42501'; END IF;

  -- Credential must still be approved, not expired, with an active assignment.
  SELECT c.* INTO v_cred FROM public.pharmacist_credentials c
    WHERE c.user_id = auth.uid() AND c.pharmacy_id = p_pharmacy
      AND c.verification_status = 'approved'
      AND (c.expires_on IS NULL OR c.expires_on >= current_date)
    LIMIT 1;
  IF v_cred IS NULL THEN RAISE EXCEPTION 'SHIFT_EXPIRED' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.pharmacy_staff s
                   WHERE s.pharmacy_id = p_pharmacy AND s.user_id = auth.uid()
                     AND s.is_active AND s.role IN ('pharmacist','owner','manager')) THEN
    RAISE EXCEPTION 'NOT_ASSIGNED' USING ERRCODE='42501';
  END IF;
  RETURN v_shift;
END $$;
REVOKE ALL ON FUNCTION public.assert_active_pharmacist_shift(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.assert_active_pharmacist_shift(uuid) TO authenticated;

-- ── set_pharmacist_pin ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_pharmacist_pin(p_pin text)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = public, private, extensions
AS $$
DECLARE v_iat bigint;
BEGIN
  IF auth.uid() IS NULL THEN RETURN jsonb_build_object('ok',false,'code','NOT_AUTHENTICATED'); END IF;
  -- recent-session guard (token issued within the last hour)
  v_iat := NULLIF(auth.jwt()->>'iat','')::bigint;
  IF v_iat IS NOT NULL AND v_iat < extract(epoch from now())::bigint - 3600 THEN
    RETURN jsonb_build_object('ok',false,'code','REAUTH_REQUIRED');
  END IF;
  IF private.pin_is_weak(p_pin) THEN RETURN jsonb_build_object('ok',false,'code','WEAK_PIN'); END IF;
  INSERT INTO public.pharmacist_pins (user_id, pin_hash, failed_count, locked_until, changed_at)
  VALUES (auth.uid(), private.hash_pin(p_pin), 0, NULL, now())
  ON CONFLICT (user_id) DO UPDATE
    SET pin_hash = excluded.pin_hash, failed_count = 0, locked_until = NULL, changed_at = now();
  RETURN jsonb_build_object('ok',true,'code','PIN_SET');
END $$;
REVOKE ALL ON FUNCTION public.set_pharmacist_pin(text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.set_pharmacist_pin(text) TO authenticated;

-- ── Internal: check a PIN with lockout (5 fails → 15 min). Returns typed code.
CREATE OR REPLACE FUNCTION private.check_pin_locked(p_pin text, p_max int DEFAULT 5, p_lock_mins int DEFAULT 15)
 RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = private, public, extensions
AS $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.pharmacist_pins WHERE user_id = auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RETURN 'NO_PIN'; END IF;
  IF r.locked_until IS NOT NULL AND r.locked_until > now() THEN RETURN 'PIN_LOCKED'; END IF;
  IF private.pin_matches(r.pin_hash, p_pin) THEN
    UPDATE public.pharmacist_pins SET failed_count = 0, locked_until = NULL WHERE user_id = auth.uid();
    RETURN 'OK';
  END IF;
  UPDATE public.pharmacist_pins
     SET failed_count = failed_count + 1,
         locked_until = CASE WHEN failed_count + 1 >= p_max
                             THEN now() + make_interval(mins => p_lock_mins) ELSE locked_until END
   WHERE user_id = auth.uid();
  SELECT * INTO r FROM public.pharmacist_pins WHERE user_id = auth.uid();
  IF r.locked_until IS NOT NULL AND r.locked_until > now() THEN RETURN 'PIN_LOCKED'; END IF;
  RETURN 'PIN_WRONG';
END $$;
REVOKE ALL ON FUNCTION private.check_pin_locked(text,int,int) FROM public, anon, authenticated;

-- ── verify_shift_pin (unlock screen / approval sign-off) ─────────────────────
CREATE OR REPLACE FUNCTION public.verify_shift_pin(p_pin text)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = public, private
AS $$
DECLARE v text;
BEGIN
  IF auth.uid() IS NULL THEN RETURN jsonb_build_object('ok',false,'code','NOT_AUTHENTICATED'); END IF;
  v := private.check_pin_locked(p_pin);
  RETURN jsonb_build_object('ok', v='OK', 'code', CASE WHEN v='OK' THEN 'VERIFIED' ELSE v END);
END $$;
REVOKE ALL ON FUNCTION public.verify_shift_pin(text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.verify_shift_pin(text) TO authenticated;

-- ── start_pharmacist_shift (Section 6.5) ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.start_pharmacist_shift(
  p_pharmacy uuid,
  p_registration_number text,
  p_pin text,
  p_entry_method text DEFAULT 'scan',
  p_device_id text DEFAULT NULL,
  p_statement_version text DEFAULT NULL,
  p_request_key text DEFAULT NULL,
  p_shift_hours int DEFAULT 12)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = public, private, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cred record; v_existing uuid; v_shift uuid; v_pinres text;
  v_name_norm text; v_cred_name_norm text;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('ok',false,'code','NOT_AUTHENTICATED'); END IF;

  -- Idempotency: same request key returns the same shift.
  IF p_request_key IS NOT NULL THEN
    SELECT id INTO v_shift FROM public.pharmacist_shifts
      WHERE pharmacist_user_id = v_uid AND request_key = p_request_key;
    IF v_shift IS NOT NULL THEN
      RETURN jsonb_build_object('ok',true,'code','SHIFT_ACTIVE','shift_id',v_shift,'idempotent',true);
    END IF;
  END IF;

  -- Close our own open-but-expired shift first (don't wait for the cron).
  UPDATE public.pharmacist_shifts
     SET ended_at = now(), end_reason = 'timeout', ended_by = v_uid
   WHERE pharmacist_user_id = v_uid AND ended_at IS NULL AND expires_at <= now();

  -- Attempt-limit short-circuit (also logs below).
  SELECT * INTO v_cred FROM public.pharmacist_pins WHERE user_id = v_uid;
  IF FOUND AND v_cred.locked_until IS NOT NULL AND v_cred.locked_until > now() THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','PIN_LOCKED',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','PIN_LOCKED');
  END IF;

  -- Load the approved credential for this pharmacy and match reg + name.
  SELECT c.* INTO v_cred FROM public.pharmacist_credentials c
    WHERE c.user_id = v_uid AND c.pharmacy_id = p_pharmacy
    ORDER BY (c.verification_status='approved') DESC, c.created_at DESC LIMIT 1;

  IF v_cred.id IS NULL THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','NO_CREDENTIAL',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','NOT_VERIFIED');
  END IF;

  -- Registration number must match the approved record (hash compare).
  IF v_cred.registration_number_hash IS DISTINCT FROM private.reg_hash(p_registration_number) THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','REG_MISMATCH',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','NOT_VERIFIED');
  END IF;

  -- Status + expiry + assignment.
  IF v_cred.verification_status = 'pending' OR v_cred.verification_status = 'in_review' THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','CREDENTIAL_PENDING',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','CREDENTIAL_PENDING');
  END IF;
  IF v_cred.verification_status <> 'approved' THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','NOT_APPROVED',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','NOT_VERIFIED');
  END IF;
  IF v_cred.expires_on IS NOT NULL AND v_cred.expires_on < current_date THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','REGISTRATION_EXPIRED',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','REGISTRATION_EXPIRED');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.pharmacy_staff s
                   WHERE s.pharmacy_id = p_pharmacy AND s.user_id = v_uid
                     AND s.is_active AND s.role IN ('pharmacist','owner','manager')) THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','NOT_ASSIGNED',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','NOT_ASSIGNED');
  END IF;

  -- PIN (with lockout). Must persist the failure counter → not raised.
  v_pinres := private.check_pin_locked(p_pin);
  IF v_pinres <> 'OK' THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused',v_pinres,p_device_id);
    RETURN jsonb_build_object('ok',false,'code', CASE WHEN v_pinres='NO_PIN' THEN 'NOT_VERIFIED' ELSE v_pinres END);
  END IF;

  -- No other open shift for this pharmacist.
  SELECT id INTO v_existing FROM public.pharmacist_shifts
    WHERE pharmacist_user_id = v_uid AND ended_at IS NULL AND expires_at > now() LIMIT 1;
  IF v_existing IS NOT NULL THEN
    INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
    VALUES (v_uid,p_pharmacy,'refused','SHIFT_ALREADY_ACTIVE',p_device_id);
    RETURN jsonb_build_object('ok',false,'code','SHIFT_ALREADY_ACTIVE','shift_id',v_existing);
  END IF;

  -- Open the shift (server time).
  INSERT INTO public.pharmacist_shifts(
      pharmacist_user_id, pharmacy_id, credential_id, started_at, expires_at,
      entry_method, device_id, statement_version, confirmed_at, request_key)
  VALUES (v_uid, p_pharmacy, v_cred.id, now(), now() + make_interval(hours => p_shift_hours),
      CASE WHEN p_entry_method='manual' THEN 'manual' ELSE 'scan' END,
      p_device_id, p_statement_version, now(), p_request_key)
  RETURNING id INTO v_shift;

  INSERT INTO public.shift_verification_attempts(user_id,pharmacy_id,result,reason_code,device_id)
  VALUES (v_uid,p_pharmacy,'success',NULL,p_device_id);
  PERFORM public.pharmacy_audit('shift.start','shift',v_shift,p_pharmacy,'pharmacist','success',
    jsonb_build_object('entry_method',p_entry_method));
  RETURN jsonb_build_object('ok',true,'code','SHIFT_STARTED','shift_id',v_shift);
END $$;
REVOKE ALL ON FUNCTION public.start_pharmacist_shift(uuid,text,text,text,text,text,text,int) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.start_pharmacist_shift(uuid,text,text,text,text,text,text,int) TO authenticated;

-- ── get_my_active_shift ──────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_my_active_shift()
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path = public
AS $$
  SELECT COALESCE(
    (SELECT to_jsonb(s) || jsonb_build_object('pharmacy_name',
             (SELECT business_name FROM public.pharmacies p WHERE p.id = s.pharmacy_id))
       FROM public.pharmacist_shifts s
      WHERE s.pharmacist_user_id = auth.uid() AND s.ended_at IS NULL AND s.expires_at > now()
      ORDER BY s.started_at DESC LIMIT 1),
    'null'::jsonb);
$$;
REVOKE ALL ON FUNCTION public.get_my_active_shift() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.get_my_active_shift() TO authenticated;

-- ── end_pharmacist_shift (self or manager) ───────────────────────────────────
CREATE OR REPLACE FUNCTION public.end_pharmacist_shift(p_shift_id uuid, p_reason text DEFAULT 'self')
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = public, private
AS $$
DECLARE s record; v_reason text;
BEGIN
  SELECT * INTO s FROM public.pharmacist_shifts WHERE id = p_shift_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','NOT_FOUND'); END IF;
  IF s.ended_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok',true,'code','ALREADY_ENDED','shift_id',s.id);
  END IF;
  IF s.pharmacist_user_id = auth.uid() THEN
    v_reason := 'self';
  ELSIF private.is_pharmacy_manager(s.pharmacy_id) THEN
    v_reason := 'manager';
  ELSE
    RETURN jsonb_build_object('ok',false,'code','FORBIDDEN');
  END IF;
  UPDATE public.pharmacist_shifts
     SET ended_at = now(), end_reason = v_reason, ended_by = auth.uid()
   WHERE id = p_shift_id;
  PERFORM public.pharmacy_audit('shift.end','shift',p_shift_id,s.pharmacy_id,
    CASE WHEN v_reason='manager' THEN 'manager' ELSE 'pharmacist' END,'success',
    jsonb_build_object('reason',v_reason));
  RETURN jsonb_build_object('ok',true,'code','SHIFT_ENDED','shift_id',p_shift_id);
END $$;
REVOKE ALL ON FUNCTION public.end_pharmacist_shift(uuid,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.end_pharmacist_shift(uuid,text) TO authenticated;

-- ── Auto-end job: close expired shifts + end shifts whose credential lapsed ──
CREATE OR REPLACE FUNCTION public.reconcile_pharmacist_shifts()
 RETURNS int LANGUAGE plpgsql VOLATILE SECURITY DEFINER
 SET search_path = public
AS $$
DECLARE n int;
BEGIN
  WITH done AS (
    UPDATE public.pharmacist_shifts s
       SET ended_at = now(),
           end_reason = CASE
             WHEN s.expires_at <= now() THEN 'timeout'
             WHEN NOT EXISTS (SELECT 1 FROM public.pharmacist_credentials c
                                WHERE c.user_id = s.pharmacist_user_id AND c.pharmacy_id = s.pharmacy_id
                                  AND c.verification_status = 'approved'
                                  AND (c.expires_on IS NULL OR c.expires_on >= current_date))
               THEN 'registration_expired'
             ELSE 'suspended' END
     WHERE s.ended_at IS NULL
       AND (s.expires_at <= now()
            OR NOT EXISTS (SELECT 1 FROM public.pharmacist_credentials c
                             WHERE c.user_id = s.pharmacist_user_id AND c.pharmacy_id = s.pharmacy_id
                               AND c.verification_status = 'approved'
                               AND (c.expires_on IS NULL OR c.expires_on >= current_date))
            OR NOT EXISTS (SELECT 1 FROM public.pharmacy_staff st
                             WHERE st.pharmacy_id = s.pharmacy_id AND st.user_id = s.pharmacist_user_id
                               AND st.is_active AND st.role IN ('pharmacist','owner','manager')))
    RETURNING 1)
  SELECT count(*) INTO n FROM done;
  RETURN n;
END $$;
REVOKE ALL ON FUNCTION public.reconcile_pharmacist_shifts() FROM public, anon, authenticated;

NOTIFY pgrst, 'reload schema';
