-- Make flight_bookings cancellations reach the customer's Realtime stream.
--
-- The customer app subscribes with a server-side filter (.eq('user_id', uid)).
-- Under the default replica identity (primary key only), an UPDATE's old tuple
-- and a DELETE carry just the PK, so a filter on user_id can't be evaluated and
-- the event may never be delivered. REPLICA IDENTITY FULL publishes the whole
-- row for UPDATE/DELETE, so status -> 'cancelled' reliably pushes live to the
-- customer's My Flights / home "next flight". (Already in supabase_realtime.)

ALTER TABLE flight_bookings REPLICA IDENTITY FULL;

NOTIFY pgrst, 'reload schema';
