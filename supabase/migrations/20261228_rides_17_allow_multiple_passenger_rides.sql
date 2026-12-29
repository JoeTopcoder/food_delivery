-- HotBite Rides — allow a passenger to have more than one ride at a time.
--
-- uq_passenger_active_ride enforced ONE active/scheduled ride per customer, so a
-- passenger with a scheduled booking (or any in-progress ride) could not book a
-- second ride — e.g. scheduling for later and then booking a ride now, or booking
-- for themselves and for someone else at the same time. The product wants these
-- concurrent bookings, so we drop that constraint.
--
-- The driver-side guard (uq_driver_active_ride — one in-progress trip per driver)
-- is intentionally kept: a driver can still only be on one live trip.

DROP INDEX IF EXISTS public.uq_passenger_active_ride;

NOTIFY pgrst, 'reload schema';
