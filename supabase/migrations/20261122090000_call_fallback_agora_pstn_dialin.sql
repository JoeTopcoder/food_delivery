-- ============================================================================
-- CALL FALLBACK — Agora PSTN pivot + §3 carrier dial-in (no-mobile-data) path.
--
-- Builds on 20261003010000/020000 (the Twilio-era foundation). Adds:
--   • independent flags for the ONLINE (PSTN outbound) and DIAL-IN paths,
--   • 'agora' as a selectable provider,
--   • dial-in ROUTES: a rider with carrier voice but no data dials a HotBite
--     relay number and enters an order-scoped PIN; Agora's inbound call-lookup
--     validates it server-side, bridges the rider's phone leg into a private
--     channel, then the gateway dials the customer into the same channel.
--
-- Privacy/security: the customer's number is NEVER in a rider-readable row.
-- The route exposes only the relay number + PIN + expiry to the assigned rider
-- (their own credential). Validation re-checks assignment + eligibility, matches
-- the inbound caller to the rider's verified phone, rate-limits PIN attempts,
-- and fails CLOSED. Routes are revoked on delivery, cancellation, reassignment,
-- or expiry, and the server rejects revoked routes even if a device cached them.
-- ============================================================================

-- ── Flags + tunables ────────────────────────────────────────────────────────
INSERT INTO public.app_config (key, value) VALUES
  ('call_fallback_online_enabled',       'false'), -- §2 PSTN outbound (rider has data)
  ('call_fallback_dialin_enabled',       'false'), -- §3 carrier dial-in (no data)
  ('call_fallback_dialin_ttl_minutes',   '60'),    -- route lifetime
  ('call_fallback_dialin_pin_attempts',  '5'),     -- max wrong-PIN tries per route
  ('call_fallback_dialin_require_callerid','true'),-- reject if caller ID can't be matched
  ('call_fallback_dialin_number',         '')      -- HotBite relay number riders dial (E.164)
ON CONFLICT (key) DO NOTHING;

-- Keep the master switch; the two sub-flags gate each path independently. A path
-- is live only when BOTH the master and its sub-flag are on.
CREATE OR REPLACE FUNCTION public.call_fallback_online_enabled()
  RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp
AS $$
  SELECT public.call_fallback_enabled()
     AND coalesce((SELECT value IN ('true','1') FROM public.app_config
                   WHERE key='call_fallback_online_enabled'), false);
$$;
CREATE OR REPLACE FUNCTION public.call_fallback_dialin_enabled()
  RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp
AS $$
  SELECT public.call_fallback_enabled()
     AND coalesce((SELECT value IN ('true','1') FROM public.app_config
                   WHERE key='call_fallback_dialin_enabled'), false);
$$;
GRANT EXECUTE ON FUNCTION public.call_fallback_online_enabled() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.call_fallback_dialin_enabled() TO authenticated, service_role;

-- ── Dial-in routes ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.call_fallback_dialin_routes (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id          uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  driver_user_id    uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  customer_user_id  uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  relay_number      text NOT NULL,
  pin               text NOT NULL,
  channel           text,                       -- assigned when the route is consumed
  status            text NOT NULL DEFAULT 'active'
                      CHECK (status IN ('active','consumed','revoked','expired')),
  pin_attempts      int  NOT NULL DEFAULT 0,
  expires_at        timestamptz NOT NULL,
  consumed_at       timestamptz,
  created_at        timestamptz NOT NULL DEFAULT now()
);
-- One ACTIVE route per order+driver (dedupe via partial unique index).
CREATE UNIQUE INDEX IF NOT EXISTS uq_cf_dialin_active
  ON public.call_fallback_dialin_routes(order_id, driver_user_id)
  WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_cf_dialin_pin ON public.call_fallback_dialin_routes(pin)
  WHERE status = 'active';

ALTER TABLE public.call_fallback_dialin_routes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.call_fallback_dialin_routes FROM anon, authenticated;
-- No direct table access for riders; everything goes through the RPCs below.
DROP POLICY IF EXISTS cf_dialin_admin_read ON public.call_fallback_dialin_routes;
CREATE POLICY cf_dialin_admin_read ON public.call_fallback_dialin_routes
  FOR SELECT TO authenticated USING (public.is_admin());
GRANT SELECT ON public.call_fallback_dialin_routes TO authenticated; -- gated by policy

-- Rider issues/refreshes a dial-in route for an order they're assigned to.
-- Returns ONLY the relay number + PIN + expiry (never the customer's number).
CREATE OR REPLACE FUNCTION public.cf_issue_dialin_route(p_order_id uuid)
  RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_driver uuid := auth.uid();
  v_customer uuid;
  v_relay text := coalesce((SELECT value FROM public.app_config
                            WHERE key='call_fallback_dialin_number'), '');
  v_ttl int := public.cf_config_int('call_fallback_dialin_ttl_minutes', 60);
  v_row public.call_fallback_dialin_routes;
BEGIN
  IF v_driver IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT public.call_fallback_dialin_enabled() THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'disabled');
  END IF;

  v_customer := public.cf_order_callable_for_driver(p_order_id, v_driver);
  IF v_customer IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  -- Reuse an existing active, unexpired route (idempotent).
  SELECT * INTO v_row FROM public.call_fallback_dialin_routes
   WHERE order_id = p_order_id AND driver_user_id = v_driver
     AND status = 'active' AND expires_at > now()
   LIMIT 1;

  IF NOT FOUND THEN
    -- Expire any stale active rows first so the unique index is free.
    UPDATE public.call_fallback_dialin_routes
       SET status = 'expired'
     WHERE order_id = p_order_id AND driver_user_id = v_driver AND status = 'active';

    INSERT INTO public.call_fallback_dialin_routes
      (order_id, driver_user_id, customer_user_id, relay_number, pin, expires_at)
    VALUES
      (p_order_id, v_driver, v_customer,
       nullif(v_relay,''),
       lpad((floor(random()*1000000))::int::text, 6, '0'),
       now() + make_interval(mins => v_ttl))
    RETURNING * INTO v_row;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'route_id', v_row.id,
    'relay_number', v_row.relay_number,
    'pin', v_row.pin,
    'expires_at', v_row.expires_at
  );
END;
$$;
GRANT EXECUTE ON FUNCTION public.cf_issue_dialin_route(uuid) TO authenticated;

-- Revoke all active dial-in routes for an order (delivery/cancel/reassign).
CREATE OR REPLACE FUNCTION public.cf_revoke_dialin_routes(p_order_id uuid)
  RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
  UPDATE public.call_fallback_dialin_routes
     SET status = 'revoked'
   WHERE order_id = p_order_id AND status = 'active';
$$;

-- SERVICE-ONLY: validate an inbound dial-in lookup. Re-checks relay number, PIN,
-- expiry, active order + current assignment, and (when required) that the inbound
-- caller matches the rider's verified phone. Rate-limits PIN attempts. On success
-- atomically consumes the route, assigns a private channel, and returns the
-- customer's number (service-only). Fails CLOSED. NEVER call from a client.
CREATE OR REPLACE FUNCTION public.cf_validate_dialin_lookup(
  p_relay text, p_pin text, p_caller_phone text, p_channel text)
  RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_role text := coalesce(auth.role(), '');
  v_row public.call_fallback_dialin_routes;
  v_driver_phone text;
  v_customer_phone text;
  v_max_attempts int := public.cf_config_int('call_fallback_dialin_pin_attempts', 5);
  v_require_cid boolean := coalesce((SELECT value IN ('true','1') FROM public.app_config
                                     WHERE key='call_fallback_dialin_require_callerid'), true);
BEGIN
  -- Service-role / direct SQL only (no JWT). Fail closed otherwise.
  IF NOT (v_role = 'service_role' OR (auth.uid() IS NULL AND v_role = '')) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'forbidden');
  END IF;
  IF NOT public.call_fallback_dialin_enabled() THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'disabled');
  END IF;

  SELECT * INTO v_row FROM public.call_fallback_dialin_routes
   WHERE status = 'active' AND pin = p_pin
     AND (relay_number IS NULL OR relay_number = p_relay)
   FOR UPDATE
   LIMIT 1;

  IF NOT FOUND THEN
    -- Count the failed attempt against any active route on this relay so a
    -- guesser is throttled even without a matching PIN.
    UPDATE public.call_fallback_dialin_routes
       SET pin_attempts = pin_attempts + 1,
           status = CASE WHEN pin_attempts + 1 >= v_max_attempts THEN 'revoked' ELSE status END
     WHERE status = 'active' AND (relay_number IS NULL OR relay_number = p_relay);
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_pin');
  END IF;

  IF v_row.expires_at <= now() THEN
    UPDATE public.call_fallback_dialin_routes SET status = 'expired' WHERE id = v_row.id;
    RETURN jsonb_build_object('ok', false, 'reason', 'expired');
  END IF;

  -- Still assigned + order still eligible?
  IF public.cf_order_callable_for_driver(v_row.order_id, v_row.driver_user_id) IS NULL THEN
    UPDATE public.call_fallback_dialin_routes SET status = 'revoked' WHERE id = v_row.id;
    RETURN jsonb_build_object('ok', false, 'reason', 'order_ineligible');
  END IF;

  -- Caller-ID match (verified rider phone). Fail closed if required + unmatched.
  SELECT d.phone_number INTO v_driver_phone
    FROM public.drivers d WHERE d.user_id = v_row.driver_user_id;
  IF v_require_cid THEN
    IF p_caller_phone IS NULL OR p_caller_phone = '' OR v_driver_phone IS NULL
       OR regexp_replace(p_caller_phone,'\D','','g') NOT LIKE
          '%' || right(regexp_replace(v_driver_phone,'\D','','g'), 7) THEN
      UPDATE public.call_fallback_dialin_routes
         SET pin_attempts = pin_attempts + 1 WHERE id = v_row.id;
      RETURN jsonb_build_object('ok', false, 'reason', 'caller_id_mismatch');
    END IF;
  END IF;

  -- Consume atomically + assign the private channel.
  UPDATE public.call_fallback_dialin_routes
     SET status = 'consumed', consumed_at = now(), channel = p_channel
   WHERE id = v_row.id;

  SELECT phone INTO v_customer_phone FROM public.users WHERE id = v_row.customer_user_id;

  RETURN jsonb_build_object(
    'ok', true,
    'route_id', v_row.id,
    'order_id', v_row.order_id,
    'channel', p_channel,
    'customer_phone', v_customer_phone   -- service-only; never returned to a client
  );
END;
$$;
GRANT EXECUTE ON FUNCTION public.cf_validate_dialin_lookup(text,text,text,text) TO service_role;

-- Auto-revoke routes when an order leaves an eligible state (delivered/cancelled
-- or the driver changes).
CREATE OR REPLACE FUNCTION public.cf_dialin_revoke_on_order_change()
  RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
BEGIN
  IF (NEW.status IN ('delivered','cancelled','declined','rejected'))
     OR (NEW.driver_id IS DISTINCT FROM OLD.driver_id) THEN
    UPDATE public.call_fallback_dialin_routes
       SET status = 'revoked'
     WHERE order_id = NEW.id AND status = 'active';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_cf_dialin_revoke ON public.orders;
CREATE TRIGGER trg_cf_dialin_revoke
  AFTER UPDATE OF status, driver_id ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.cf_dialin_revoke_on_order_change();

NOTIFY pgrst, 'reload schema';
