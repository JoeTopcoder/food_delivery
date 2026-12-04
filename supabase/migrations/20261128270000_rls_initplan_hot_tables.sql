-- ============================================================================
-- Database linter fix (Supabase advisor 0003_auth_rls_initplan) - HOT TABLES.
-- Wraps auth.uid() as (select auth.uid()) so the planner evaluates it ONCE per
-- query (initplan) instead of once per row. Authorization logic is byte-for-byte
-- identical; this is a pure performance change. Only the 20 flagged policies on
-- orders/order_items/wallet_transactions/driver_locations/payments are touched;
-- admin_*/*_anyone_read policies (which use helper fns) are left untouched.
-- Applied atomically. Verified in BEGIN..ROLLBACK with a self-diff + JWT-claim
-- negative tests before the real apply.
-- ============================================================================

BEGIN;

DROP POLICY IF EXISTS "driver_locations_self_write" ON public.driver_locations;
CREATE POLICY "driver_locations_self_write" ON public.driver_locations
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.uid()) = driver_id));

DROP POLICY IF EXISTS "customers_insert_own_order_items" ON public.order_items;
CREATE POLICY "customers_insert_own_order_items" ON public.order_items
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_items.order_id) AND (o.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "customers_select_own_order_items" ON public.order_items;
CREATE POLICY "customers_select_own_order_items" ON public.order_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_items.order_id) AND (o.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "drivers_select_order_items" ON public.order_items;
CREATE POLICY "drivers_select_order_items" ON public.order_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM (orders o
     JOIN drivers d ON ((d.id = o.driver_id)))
  WHERE ((o.id = order_items.order_id) AND (d.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "order_items_via_order" ON public.order_items;
CREATE POLICY "order_items_via_order" ON public.order_items
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_items.order_id) AND ((o.user_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM restaurants r
          WHERE ((r.id = o.restaurant_id) AND (r.owner_id = (select auth.uid()))))))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_items.order_id) AND (o.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "restaurant_owners_select_order_items" ON public.order_items;
CREATE POLICY "restaurant_owners_select_order_items" ON public.order_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM (orders o
     JOIN restaurants r ON ((r.id = o.restaurant_id)))
  WHERE ((o.id = order_items.order_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "customers_insert_own_orders" ON public.orders;
CREATE POLICY "customers_insert_own_orders" ON public.orders
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customers_select_own_orders" ON public.orders;
CREATE POLICY "customers_select_own_orders" ON public.orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customers_update_own_orders" ON public.orders;
CREATE POLICY "customers_update_own_orders" ON public.orders
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "drivers_select_assigned_orders" ON public.orders;
CREATE POLICY "drivers_select_assigned_orders" ON public.orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = orders.driver_id) AND (d.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "drivers_select_available_orders" ON public.orders;
CREATE POLICY "drivers_select_available_orders" ON public.orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((driver_id IS NULL) AND (status = ANY (ARRAY['pending'::text, 'confirmed'::text, 'preparing'::text, 'ready'::text])) AND ((payment_method <> ALL (ARRAY['stripe'::text, 'card'::text])) OR (payment_status = 'completed'::text)) AND ((scheduled_for IS NULL) OR (scheduled_for <= (now() + '01:15:00'::interval))) AND (EXISTS ( SELECT 1
   FROM drivers d
  WHERE (d.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "drivers_update_assigned_orders" ON public.orders;
CREATE POLICY "drivers_update_assigned_orders" ON public.orders
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = orders.driver_id) AND (d.user_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = orders.driver_id) AND (d.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "orders_customer_insert" ON public.orders;
CREATE POLICY "orders_customer_insert" ON public.orders
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "orders_party_select" ON public.orders;
CREATE POLICY "orders_party_select" ON public.orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((((select auth.uid()) = user_id) OR (EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = orders.restaurant_id) AND (r.owner_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = orders.driver_id) AND (d.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "orders_party_update" ON public.orders;
CREATE POLICY "orders_party_update" ON public.orders
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = orders.restaurant_id) AND (r.owner_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = orders.driver_id) AND (d.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "restaurant_owners_select_orders" ON public.orders;
CREATE POLICY "restaurant_owners_select_orders" ON public.orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = orders.restaurant_id) AND (r.owner_id = (select auth.uid()))))) AND (status <> 'draft'::text) AND ((payment_method <> ALL (ARRAY['stripe'::text, 'card'::text])) OR (payment_status = 'completed'::text))));

DROP POLICY IF EXISTS "restaurant_owners_update_orders" ON public.orders;
CREATE POLICY "restaurant_owners_update_orders" ON public.orders
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = orders.restaurant_id) AND (r.owner_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = orders.restaurant_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "payments_party_read" ON public.payments;
CREATE POLICY "payments_party_read" ON public.payments
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((((select auth.uid()) = user_id) OR (EXISTS ( SELECT 1
   FROM (orders o
     JOIN restaurants r ON ((r.id = o.restaurant_id)))
  WHERE ((o.id = payments.order_id) AND (r.owner_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "payments_self_insert" ON public.payments;
CREATE POLICY "payments_self_insert" ON public.payments
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "users_select_own_payments" ON public.payments;
CREATE POLICY "users_select_own_payments" ON public.payments
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_transactions" ON public.wallet_transactions;
CREATE POLICY "users_read_own_transactions" ON public.wallet_transactions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

NOTIFY pgrst, 'reload schema';
COMMIT;
