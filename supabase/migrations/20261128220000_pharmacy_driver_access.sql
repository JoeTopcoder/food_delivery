-- ============================================================================
-- HotBite Pharmacy — Phase 6 driver access (security hardening + RPC).
--
-- The delivery read policy previously let the assigned driver SELECT their
-- pharmacy_deliveries row — which includes pickup_pin and delivery_pin. That
-- would defeat the whole point of the PINs (a driver could read the recipient's
-- delivery PIN instead of being given it at handover). Fix:
--   1) Remove the driver from the direct table read policy (pharmacy + customer
--      + admin keep it; they legitimately need the PINs — the pharmacy to hand
--      the pickup PIN to the driver, the customer to receive the delivery PIN).
--   2) Give drivers a SECURITY DEFINER RPC that returns ONLY their assigned
--      deliveries, WITHOUT the PIN columns and without any clinical data.
-- The verify_pharmacy_pickup/verify_pharmacy_delivery RPCs compare the PIN
-- server-side, so the driver never needs to read it.
-- ============================================================================

DROP POLICY IF EXISTS pharmacy_deliveries_read ON public.pharmacy_deliveries;
CREATE POLICY pharmacy_deliveries_read ON public.pharmacy_deliveries FOR SELECT TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)
         OR public.is_admin()
         OR EXISTS (SELECT 1 FROM public.pharmacy_orders o
                    WHERE o.id = order_id AND o.customer_id = auth.uid()));

-- Driver's own assigned deliveries — minimal fields, NO pins, NO medication.
CREATE OR REPLACE FUNCTION public.pharmacy_driver_deliveries()
RETURNS TABLE(
  id uuid,
  order_reference text,
  status text,
  pickup_address text,
  pickup_lat double precision,
  pickup_lng double precision,
  dropoff_address text,
  dropoff_lat double precision,
  dropoff_lng double precision,
  authorized_recipient text,
  package_count int,
  handling_flags text[],
  leave_unattended_allowed boolean,
  payout_cents bigint,
  assigned_at timestamptz
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT d.id, o.reference_no, d.status, d.pickup_address, d.pickup_lat, d.pickup_lng,
         d.dropoff_address, d.dropoff_lat, d.dropoff_lng, d.authorized_recipient,
         d.package_count, d.handling_flags, d.leave_unattended_allowed,
         d.payout_cents, d.assigned_at
  FROM public.pharmacy_deliveries d
  JOIN public.pharmacy_orders o ON o.id = d.order_id
  WHERE d.driver_id = auth.uid()
    AND d.status IN ('assigned','arrived_pickup','picked_up','in_transit')
  ORDER BY d.assigned_at ASC NULLS LAST;
$$;
REVOKE ALL ON FUNCTION public.pharmacy_driver_deliveries() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_driver_deliveries() TO authenticated;

-- Available food-approved drivers for a pharmacy to assign (name + their USER
-- id, which is what pharmacy_deliveries.driver_id / assign_pharmacy_driver use).
CREATE OR REPLACE FUNCTION public.pharmacy_available_drivers()
RETURNS TABLE(user_id uuid, full_name text, is_online boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  -- Only pharmacy staff/owners or admins may enumerate drivers.
  IF NOT (public.is_admin()
          OR EXISTS (SELECT 1 FROM public.pharmacies p WHERE p.owner_id = auth.uid())
          OR EXISTS (SELECT 1 FROM public.pharmacy_staff s
                     WHERE s.user_id = auth.uid() AND s.is_active = true)) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
    SELECT dr.user_id, dr.full_name, dr.is_online
    FROM public.drivers dr
    WHERE dr.user_id IS NOT NULL
      AND dr.is_food_driver_approved = true
    ORDER BY dr.is_online DESC, dr.full_name;
END; $$;
REVOKE ALL ON FUNCTION public.pharmacy_available_drivers() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_available_drivers() TO authenticated;

NOTIFY pgrst, 'reload schema';
