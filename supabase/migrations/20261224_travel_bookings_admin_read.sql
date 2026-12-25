-- Let admins see every flight / stay / car booking (not just their own) so the
-- admin Travel Bookings screen can list them. is_admin() enforces admin+aal2.

DROP POLICY IF EXISTS flight_bookings_admin_read ON public.flight_bookings;
CREATE POLICY flight_bookings_admin_read ON public.flight_bookings
  FOR SELECT TO authenticated USING (public.is_admin());

DROP POLICY IF EXISTS stay_bookings_admin_read ON public.stay_bookings;
CREATE POLICY stay_bookings_admin_read ON public.stay_bookings
  FOR SELECT TO authenticated USING (public.is_admin());

DROP POLICY IF EXISTS car_bookings_admin_read ON public.car_bookings;
CREATE POLICY car_bookings_admin_read ON public.car_bookings
  FOR SELECT TO authenticated USING (public.is_admin());

NOTIFY pgrst, 'reload schema';
