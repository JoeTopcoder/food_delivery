-- ============================================================================
-- HotBite Rides — Phase 9: safety RPCs.
--   raise_sos            : log an incident (works with OR without an active
--                          ride — ride_id is nullable). Records location and
--                          whether the user also dialled emergency (119 in JM).
--   trusted_contacts     : add / remove / (RLS-read) a rider's emergency contacts.
--   create_ride_share    : issue a shareable token so a trusted person can
--                          follow the live trip; revoke to stop sharing.
-- All SECURITY DEFINER, pinned to auth.uid(), revoked from public/anon.
-- ============================================================================

-- ── raise_sos ───────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.raise_sos(
  p_ride_id uuid, p_lat double precision, p_lng double precision,
  p_called_emergency boolean, p_note text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid(); v_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  -- If a ride id is given it must belong to the caller (passenger or driver).
  IF p_ride_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.ride_requests r
    WHERE r.id = p_ride_id
      AND (r.customer_id = v_uid
           OR r.driver_id = (SELECT id FROM public.drivers WHERE user_id = v_uid))
  ) THEN
    RAISE EXCEPTION 'not_your_ride';
  END IF;

  INSERT INTO public.safety_incidents (ride_id, raised_by, kind, status, location, called_emergency, payload)
  VALUES (
    p_ride_id, v_uid, 'sos', 'open',
    CASE WHEN p_lat IS NOT NULL AND p_lng IS NOT NULL
         THEN ST_SetSRID(ST_MakePoint(p_lng, p_lat),4326)::geography END,
    COALESCE(p_called_emergency, false),
    jsonb_build_object('note', p_note, 'at', now())
  ) RETURNING id INTO v_id;

  IF p_ride_id IS NOT NULL THEN
    INSERT INTO public.ride_events (ride_id, event_type, actor_id, detail)
    VALUES (p_ride_id, 'sos_raised', v_uid, jsonb_build_object('incident', v_id, 'called_emergency', COALESCE(p_called_emergency,false)));
  END IF;
  RETURN v_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.raise_sos(uuid,double precision,double precision,boolean,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.raise_sos(uuid,double precision,double precision,boolean,text) TO authenticated, service_role;

-- ── trusted contacts ────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.add_trusted_contact(p_name text, p_phone text, p_relationship text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid(); v_id uuid; v_count integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF COALESCE(trim(p_name),'')='' OR COALESCE(trim(p_phone),'')='' THEN RAISE EXCEPTION 'name_and_phone_required'; END IF;
  SELECT count(*) INTO v_count FROM public.trusted_contacts WHERE user_id = v_uid;
  IF v_count >= 5 THEN RAISE EXCEPTION 'contact_limit_reached'; END IF;
  INSERT INTO public.trusted_contacts (user_id, name, phone, relationship)
  VALUES (v_uid, trim(p_name), trim(p_phone), p_relationship) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.add_trusted_contact(text,text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.add_trusted_contact(text,text,text) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.remove_trusted_contact(p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  DELETE FROM public.trusted_contacts WHERE id = p_id AND user_id = v_uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'contact_not_found'; END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.remove_trusted_contact(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.remove_trusted_contact(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.list_trusted_contacts()
RETURNS TABLE (id uuid, name text, phone text, relationship text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  RETURN QUERY SELECT c.id, c.name, c.phone, c.relationship
    FROM public.trusted_contacts c WHERE c.user_id = v_uid ORDER BY c.created_at;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.list_trusted_contacts() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.list_trusted_contacts() TO authenticated, service_role;

-- ── ride share (follow-my-trip token) ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.create_ride_share(p_ride_id uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid(); v_token text; v_owner uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT customer_id INTO v_owner FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;

  -- Reuse an active share if one exists.
  SELECT token INTO v_token FROM public.ride_shares
    WHERE ride_id = p_ride_id AND created_by = v_uid AND NOT revoked AND expires_at > now()
    ORDER BY created_at DESC LIMIT 1;
  IF v_token IS NOT NULL THEN RETURN v_token; END IF;

  v_token := encode(extensions.gen_random_bytes(12), 'hex');
  INSERT INTO public.ride_shares (ride_id, token, created_by, expires_at)
  VALUES (p_ride_id, v_token, v_uid, now() + interval '6 hours');
  RETURN v_token;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.create_ride_share(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.create_ride_share(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.revoke_ride_share(p_ride_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  UPDATE public.ride_shares SET revoked = true
    WHERE ride_id = p_ride_id AND created_by = v_uid AND NOT revoked;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.revoke_ride_share(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.revoke_ride_share(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
