-- Database linter fix (Supabase advisor 0003_auth_rls_initplan) - FINAL BATCH.
-- Wraps auth.uid()/auth.role()/auth.jwt() as (select ...) across ALL remaining
-- flagged policies (266 policies, 126 tables). Pure performance; authorization
-- logic byte-for-byte identical, verified in BEGIN..ROLLBACK unwrap self-diff.
-- After this, zero bare auth.* calls remain in public RLS policies.
-- ============================================================

BEGIN;

DROP POLICY IF EXISTS "ad_creatives_insert" ON public.ad_creatives;
CREATE POLICY "ad_creatives_insert" ON public.ad_creatives
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((can_manage_restaurant(restaurant_id) AND (created_by = (select auth.uid()))));

DROP POLICY IF EXISTS "ad_requests_insert" ON public.ad_requests;
CREATE POLICY "ad_requests_insert" ON public.ad_requests
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((can_manage_restaurant(restaurant_id) AND (created_by = (select auth.uid()))));

DROP POLICY IF EXISTS "ai_perm_select" ON public.ai_decision_permissions;
CREATE POLICY "ai_perm_select" ON public.ai_decision_permissions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((is_ai_decision_super_admin() OR (user_id = (select auth.uid()))));

DROP POLICY IF EXISTS "ai_stage_select" ON public.ai_decision_stages;
CREATE POLICY "ai_stage_select" ON public.ai_decision_stages
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((ai_decision_room_allowed() AND (EXISTS ( SELECT 1
   FROM ai_decisions d
  WHERE ((d.id = ai_decision_stages.decision_id) AND ((d.created_by = (select auth.uid())) OR is_ai_decision_super_admin()))))));

DROP POLICY IF EXISTS "ai_dec_insert" ON public.ai_decisions;
CREATE POLICY "ai_dec_insert" ON public.ai_decisions
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((ai_decision_room_allowed() AND (created_by = (select auth.uid()))));

DROP POLICY IF EXISTS "ai_dec_select" ON public.ai_decisions;
CREATE POLICY "ai_dec_select" ON public.ai_decisions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((ai_decision_room_allowed() AND ((created_by = (select auth.uid())) OR is_ai_decision_super_admin())));

DROP POLICY IF EXISTS "ai_dec_update" ON public.ai_decisions;
CREATE POLICY "ai_dec_update" ON public.ai_decisions
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((ai_decision_room_allowed() AND ((created_by = (select auth.uid())) OR is_ai_decision_super_admin())));

DROP POLICY IF EXISTS "feedback_insert" ON public.app_feedback;
CREATE POLICY "feedback_insert" ON public.app_feedback
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "feedback_select" ON public.app_feedback;
CREATE POLICY "feedback_select" ON public.app_feedback
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "authenticated_read_payout_settings" ON public.app_payout_settings;
CREATE POLICY "authenticated_read_payout_settings" ON public.app_payout_settings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.role()) = 'authenticated'::text));

DROP POLICY IF EXISTS "service_role_write_payout_settings" ON public.app_payout_settings;
CREATE POLICY "service_role_write_payout_settings" ON public.app_payout_settings
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "service role can update theme" ON public.app_theme;
CREATE POLICY "service role can update theme" ON public.app_theme
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "banks_admin_all" ON public.banks;
CREATE POLICY "banks_admin_all" ON public.banks
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((((select auth.jwt()) ->> 'role'::text) = 'service_role'::text));

DROP POLICY IF EXISTS "calls_insert" ON public.calls;
CREATE POLICY "calls_insert" ON public.calls
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((caller_id = (select auth.uid())));

DROP POLICY IF EXISTS "calls_select" ON public.calls;
CREATE POLICY "calls_select" ON public.calls
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((caller_id = (select auth.uid())) OR (receiver_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "calls_update" ON public.calls;
CREATE POLICY "calls_update" ON public.calls
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((caller_id = (select auth.uid())) OR (receiver_id = (select auth.uid()))));

DROP POLICY IF EXISTS "bookings_insert_customer" ON public.car_service_bookings;
CREATE POLICY "bookings_insert_customer" ON public.car_service_bookings
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "bookings_select_customer" ON public.car_service_bookings;
CREATE POLICY "bookings_select_customer" ON public.car_service_bookings
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "bookings_select_provider" ON public.car_service_bookings;
CREATE POLICY "bookings_select_provider" ON public.car_service_bookings
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_bookings.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "bookings_update_customer" ON public.car_service_bookings;
CREATE POLICY "bookings_update_customer" ON public.car_service_bookings
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((customer_id = (select auth.uid())))
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "bookings_update_provider" ON public.car_service_bookings;
CREATE POLICY "bookings_update_provider" ON public.car_service_bookings
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_bookings.provider_id) AND (p.user_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_bookings.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "offerings_provider_delete" ON public.car_service_offerings;
CREATE POLICY "offerings_provider_delete" ON public.car_service_offerings
  AS PERMISSIVE
  FOR DELETE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_offerings.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "offerings_provider_insert" ON public.car_service_offerings;
CREATE POLICY "offerings_provider_insert" ON public.car_service_offerings
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_offerings.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "offerings_provider_update" ON public.car_service_offerings;
CREATE POLICY "offerings_provider_update" ON public.car_service_offerings
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_offerings.provider_id) AND (p.user_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_offerings.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "payouts_select_provider" ON public.car_service_payouts;
CREATE POLICY "payouts_select_provider" ON public.car_service_payouts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_payouts.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "availability_provider_delete" ON public.car_service_provider_availability;
CREATE POLICY "availability_provider_delete" ON public.car_service_provider_availability
  AS PERMISSIVE
  FOR DELETE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_availability.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "availability_provider_insert" ON public.car_service_provider_availability;
CREATE POLICY "availability_provider_insert" ON public.car_service_provider_availability
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_availability.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "availability_provider_update" ON public.car_service_provider_availability;
CREATE POLICY "availability_provider_update" ON public.car_service_provider_availability
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_availability.provider_id) AND (p.user_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_availability.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "provider_images_provider_delete" ON public.car_service_provider_images;
CREATE POLICY "provider_images_provider_delete" ON public.car_service_provider_images
  AS PERMISSIVE
  FOR DELETE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_images.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "provider_images_provider_insert" ON public.car_service_provider_images;
CREATE POLICY "provider_images_provider_insert" ON public.car_service_provider_images
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_images.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "provider_images_provider_update" ON public.car_service_provider_images;
CREATE POLICY "provider_images_provider_update" ON public.car_service_provider_images
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_images.provider_id) AND (p.user_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_providers p
  WHERE ((p.id = car_service_provider_images.provider_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "providers_insert_own" ON public.car_service_providers;
CREATE POLICY "providers_insert_own" ON public.car_service_providers
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "providers_update_own" ON public.car_service_providers;
CREATE POLICY "providers_update_own" ON public.car_service_providers
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_provider_insert_own" ON public.car_service_providers;
CREATE POLICY "service_provider_insert_own" ON public.car_service_providers
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_provider_read_own" ON public.car_service_providers;
CREATE POLICY "service_provider_read_own" ON public.car_service_providers
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_provider_update_own" ON public.car_service_providers;
CREATE POLICY "service_provider_update_own" ON public.car_service_providers
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "reviews_insert_customer" ON public.car_service_reviews;
CREATE POLICY "reviews_insert_customer" ON public.car_service_reviews
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((customer_id = (select auth.uid())) AND (EXISTS ( SELECT 1
   FROM car_service_bookings b
  WHERE ((b.id = car_service_reviews.booking_id) AND (b.customer_id = (select auth.uid())) AND (b.status = 'completed'::text))))));

DROP POLICY IF EXISTS "reviews_update_customer" ON public.car_service_reviews;
CREATE POLICY "reviews_update_customer" ON public.car_service_reviews
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((customer_id = (select auth.uid())))
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "presence_select" ON public.cashier_presence;
CREATE POLICY "presence_select" ON public.cashier_presence
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_restaurant_staff(restaurant_id) OR (user_id = (select auth.uid()))));

DROP POLICY IF EXISTS "shift_select" ON public.cashier_shifts;
CREATE POLICY "shift_select" ON public.cashier_shifts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_restaurant_staff(restaurant_id) OR (cashier_user_id = (select auth.uid()))));

DROP POLICY IF EXISTS "chat_reports_insert_auth" ON public.chat_reports;
CREATE POLICY "chat_reports_insert_auth" ON public.chat_reports
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((reporter_id = (select auth.uid())));

DROP POLICY IF EXISTS "companies_admin_update" ON public.companies;
CREATE POLICY "companies_admin_update" ON public.companies
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((admin_user_id = (select auth.uid())) OR is_admin()))
  WITH CHECK (((admin_user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "companies_insert" ON public.companies;
CREATE POLICY "companies_insert" ON public.companies
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((admin_user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "companies_read" ON public.companies;
CREATE POLICY "companies_read" ON public.companies
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((is_active OR (admin_user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "members_read" ON public.company_members;
CREATE POLICY "members_read" ON public.company_members
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR is_company_admin(company_id) OR is_admin()));

DROP POLICY IF EXISTS "usage_read" ON public.company_sponsorship_usage;
CREATE POLICY "usage_read" ON public.company_sponsorship_usage
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR is_company_admin(company_id) OR is_admin()));

DROP POLICY IF EXISTS "contracts_restaurant_read" ON public.contracts;
CREATE POLICY "contracts_restaurant_read" ON public.contracts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_id IN ( SELECT restaurants.id
   FROM restaurants
  WHERE (restaurants.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "conversations_insert" ON public.conversations;
CREATE POLICY "conversations_insert" ON public.conversations
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((((select auth.uid()) = ANY (participant_ids)) OR is_admin()));

DROP POLICY IF EXISTS "conversations_select" ON public.conversations;
CREATE POLICY "conversations_select" ON public.conversations
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = ANY (participant_ids)) OR is_admin()));

DROP POLICY IF EXISTS "conversations_update" ON public.conversations;
CREATE POLICY "conversations_update" ON public.conversations
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((((select auth.uid()) = ANY (participant_ids)) OR is_admin()));

DROP POLICY IF EXISTS "coverage_waitlist_own" ON public.coverage_waitlist;
CREATE POLICY "coverage_waitlist_own" ON public.coverage_waitlist
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_delivery_stops_via_group" ON public.delivery_stops;
CREATE POLICY "customer_delivery_stops_via_group" ON public.delivery_stops
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((delivery_task_id IN ( SELECT dt.id
   FROM (delivery_tasks dt
     JOIN order_groups og ON ((og.id = dt.order_group_id)))
  WHERE (og.customer_id = (select auth.uid())))));

DROP POLICY IF EXISTS "driver_own_delivery_stops" ON public.delivery_stops;
CREATE POLICY "driver_own_delivery_stops" ON public.delivery_stops
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((delivery_task_id IN ( SELECT delivery_tasks.id
   FROM delivery_tasks
  WHERE (delivery_tasks.driver_id IN ( SELECT drivers.id
           FROM drivers
          WHERE (drivers.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "customer_delivery_task_via_group" ON public.delivery_tasks;
CREATE POLICY "customer_delivery_task_via_group" ON public.delivery_tasks
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((order_group_id IN ( SELECT order_groups.id
   FROM order_groups
  WHERE (order_groups.customer_id = (select auth.uid())))));

DROP POLICY IF EXISTS "driver_own_delivery_task" ON public.delivery_tasks;
CREATE POLICY "driver_own_delivery_task" ON public.delivery_tasks
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "dineout_payments_read" ON public.dineout_payments;
CREATE POLICY "dineout_payments_read" ON public.dineout_payments
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM dineout_reservations r
  WHERE ((r.id = dineout_payments.reservation_id) AND ((r.user_id = (select auth.uid())) OR current_user_owns_restaurant(r.restaurant_id) OR is_admin())))));

DROP POLICY IF EXISTS "dineout_res_tables_read" ON public.dineout_reservation_tables;
CREATE POLICY "dineout_res_tables_read" ON public.dineout_reservation_tables
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin() OR (EXISTS ( SELECT 1
   FROM dineout_reservations r
  WHERE ((r.id = dineout_reservation_tables.reservation_id) AND (r.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "dineout_res_read" ON public.dineout_reservations;
CREATE POLICY "dineout_res_read" ON public.dineout_reservations
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR current_user_owns_restaurant(restaurant_id) OR is_admin()));

DROP POLICY IF EXISTS "dineout_hist_read" ON public.dineout_status_history;
CREATE POLICY "dineout_hist_read" ON public.dineout_status_history
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM dineout_reservations r
  WHERE ((r.id = dineout_status_history.reservation_id) AND ((r.user_id = (select auth.uid())) OR current_user_owns_restaurant(r.restaurant_id) OR is_admin())))));

DROP POLICY IF EXISTS "disputes_insert" ON public.disputes;
CREATE POLICY "disputes_insert" ON public.disputes
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "disputes_select" ON public.disputes;
CREATE POLICY "disputes_select" ON public.disputes
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "driver_reads_own_float_tx" ON public.driver_float_transactions;
CREATE POLICY "driver_reads_own_float_tx" ON public.driver_float_transactions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "driver_location_insert" ON public.driver_location_history;
CREATE POLICY "driver_location_insert" ON public.driver_location_history
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.id = driver_location_history.driver_id) AND (drivers.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "gas_exchanges_read" ON public.gas_cylinder_exchanges;
CREATE POLICY "gas_exchanges_read" ON public.gas_cylinder_exchanges
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM gas_orders o
  WHERE ((o.id = gas_cylinder_exchanges.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_gas_supplier(o.supplier_id))))));

DROP POLICY IF EXISTS "gas_order_events_read" ON public.gas_order_events;
CREATE POLICY "gas_order_events_read" ON public.gas_order_events
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM gas_orders o
  WHERE ((o.id = gas_order_events.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_gas_supplier(o.supplier_id))))));

DROP POLICY IF EXISTS "gas_order_items_read" ON public.gas_order_items;
CREATE POLICY "gas_order_items_read" ON public.gas_order_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM gas_orders o
  WHERE ((o.id = gas_order_items.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_gas_supplier(o.supplier_id))))));

DROP POLICY IF EXISTS "gas_orders_read" ON public.gas_orders;
CREATE POLICY "gas_orders_read" ON public.gas_orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((customer_id = (select auth.uid())) OR can_manage_gas_supplier(supplier_id)));

DROP POLICY IF EXISTS "group_participants_insert" ON public.group_order_participants;
CREATE POLICY "group_participants_insert" ON public.group_order_participants
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "group_participants_select" ON public.group_order_participants;
CREATE POLICY "group_participants_select" ON public.group_order_participants
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR auth_is_group_host(group_order_id)));

DROP POLICY IF EXISTS "group_participants_update" ON public.group_order_participants;
CREATE POLICY "group_participants_update" ON public.group_order_participants
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "group_orders_insert" ON public.group_orders;
CREATE POLICY "group_orders_insert" ON public.group_orders
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((host_user_id = (select auth.uid())));

DROP POLICY IF EXISTS "group_orders_select" ON public.group_orders;
CREATE POLICY "group_orders_select" ON public.group_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((host_user_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM group_order_participants
  WHERE ((group_order_participants.group_order_id = group_orders.id) AND (group_order_participants.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "group_orders_update" ON public.group_orders;
CREATE POLICY "group_orders_update" ON public.group_orders
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((host_user_id = (select auth.uid())));

DROP POLICY IF EXISTS "host_commissions_self_read" ON public.host_commissions;
CREATE POLICY "host_commissions_self_read" ON public.host_commissions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((host_id IN ( SELECT hosts.id
   FROM hosts
  WHERE (hosts.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "host_payouts_self_read" ON public.host_payouts;
CREATE POLICY "host_payouts_self_read" ON public.host_payouts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((host_id IN ( SELECT hosts.id
   FROM hosts
  WHERE (hosts.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "host_properties_self_read" ON public.host_properties;
CREATE POLICY "host_properties_self_read" ON public.host_properties
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((host_id IN ( SELECT hosts.id
   FROM hosts
  WHERE (hosts.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "hosts_self_read" ON public.hosts;
CREATE POLICY "hosts_self_read" ON public.hosts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_manage_attempts" ON public.hotel_booking_attempts;
CREATE POLICY "service_manage_attempts" ON public.hotel_booking_attempts
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_attempts" ON public.hotel_booking_attempts;
CREATE POLICY "users_read_own_attempts" ON public.hotel_booking_attempts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_manage_hotel_events" ON public.hotel_booking_events;
CREATE POLICY "service_manage_hotel_events" ON public.hotel_booking_events
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "service_manage_bookings" ON public.hotel_bookings;
CREATE POLICY "service_manage_bookings" ON public.hotel_bookings
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_bookings" ON public.hotel_bookings;
CREATE POLICY "users_read_own_bookings" ON public.hotel_bookings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_manage_hotel_content" ON public.hotel_content_cache;
CREATE POLICY "service_manage_hotel_content" ON public.hotel_content_cache
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "service_insert_searches" ON public.hotel_search_logs;
CREATE POLICY "service_insert_searches" ON public.hotel_search_logs
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_searches" ON public.hotel_search_logs;
CREATE POLICY "users_read_own_searches" ON public.hotel_search_logs
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_items_insert" ON public.laundry_booking_items;
CREATE POLICY "laundry_items_insert" ON public.laundry_booking_items
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_booking_items.booking_id) AND (b.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "laundry_items_select" ON public.laundry_booking_items;
CREATE POLICY "laundry_items_select" ON public.laundry_booking_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_booking_items.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "lbi_insert" ON public.laundry_booking_items;
CREATE POLICY "lbi_insert" ON public.laundry_booking_items
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_booking_items.booking_id) AND (b.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "lbi_select" ON public.laundry_booking_items;
CREATE POLICY "lbi_select" ON public.laundry_booking_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_booking_items.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "laundry_bookings_customer_insert" ON public.laundry_bookings;
CREATE POLICY "laundry_bookings_customer_insert" ON public.laundry_bookings
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_bookings_customer_select" ON public.laundry_bookings;
CREATE POLICY "laundry_bookings_customer_select" ON public.laundry_bookings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_bookings.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM laundry_driver_assignments
  WHERE ((laundry_driver_assignments.booking_id = laundry_bookings.id) AND (laundry_driver_assignments.driver_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_bookings_update" ON public.laundry_bookings;
CREATE POLICY "laundry_bookings_update" ON public.laundry_bookings
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_bookings.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM laundry_driver_assignments
  WHERE ((laundry_driver_assignments.booking_id = laundry_bookings.id) AND (laundry_driver_assignments.driver_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "lb_customer_insert" ON public.laundry_bookings;
CREATE POLICY "lb_customer_insert" ON public.laundry_bookings
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "lb_customer_select" ON public.laundry_bookings;
CREATE POLICY "lb_customer_select" ON public.laundry_bookings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "lb_customer_update" ON public.laundry_bookings;
CREATE POLICY "lb_customer_update" ON public.laundry_bookings
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "lb_provider_select" ON public.laundry_bookings;
CREATE POLICY "lb_provider_select" ON public.laundry_bookings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((provider_id IN ( SELECT laundry_providers.id
   FROM laundry_providers
  WHERE (laundry_providers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "lb_provider_update" ON public.laundry_bookings;
CREATE POLICY "lb_provider_update" ON public.laundry_bookings
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((provider_id IN ( SELECT laundry_providers.id
   FROM laundry_providers
  WHERE (laundry_providers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "laundry_disputes_insert" ON public.laundry_disputes;
CREATE POLICY "laundry_disputes_insert" ON public.laundry_disputes
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((opened_by = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_disputes_select" ON public.laundry_disputes;
CREATE POLICY "laundry_disputes_select" ON public.laundry_disputes
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((opened_by = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_disputes.booking_id) AND (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid())))))))) OR is_admin()));

DROP POLICY IF EXISTS "ldis_insert" ON public.laundry_disputes;
CREATE POLICY "ldis_insert" ON public.laundry_disputes
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((opened_by = (select auth.uid())));

DROP POLICY IF EXISTS "ldis_select" ON public.laundry_disputes;
CREATE POLICY "ldis_select" ON public.laundry_disputes
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((opened_by = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_disputes.booking_id) AND (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid())))))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_da_insert_admin" ON public.laundry_driver_assignments;
CREATE POLICY "laundry_da_insert_admin" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((is_admin() OR (EXISTS ( SELECT 1
   FROM (laundry_bookings b
     JOIN laundry_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = laundry_driver_assignments.booking_id) AND (p.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "laundry_da_select" ON public.laundry_driver_assignments;
CREATE POLICY "laundry_da_select" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((driver_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_driver_assignments.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_da_update_driver" ON public.laundry_driver_assignments;
CREATE POLICY "laundry_da_update_driver" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((driver_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "lda_insert" ON public.laundry_driver_assignments;
CREATE POLICY "lda_insert" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((is_admin() OR (EXISTS ( SELECT 1
   FROM (laundry_bookings b
     JOIN laundry_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = laundry_driver_assignments.booking_id) AND (p.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "lda_select" ON public.laundry_driver_assignments;
CREATE POLICY "lda_select" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((driver_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_driver_assignments.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))))))) OR is_admin()));

DROP POLICY IF EXISTS "lda_update" ON public.laundry_driver_assignments;
CREATE POLICY "lda_update" ON public.laundry_driver_assignments
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((driver_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_jobs_select" ON public.laundry_driver_jobs;
CREATE POLICY "laundry_jobs_select" ON public.laundry_driver_jobs
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((driver_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_driver_jobs.booking_id) AND (b.customer_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM (laundry_bookings b
     JOIN laundry_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = laundry_driver_jobs.booking_id) AND (p.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_jobs_update_driver" ON public.laundry_driver_jobs;
CREATE POLICY "laundry_jobs_update_driver" ON public.laundry_driver_jobs
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((driver_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_ledger_user" ON public.laundry_ledger_entries;
CREATE POLICY "laundry_ledger_user" ON public.laundry_ledger_entries
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_splits_select" ON public.laundry_payment_splits;
CREATE POLICY "laundry_splits_select" ON public.laundry_payment_splits
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_payment_splits.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_photos_insert" ON public.laundry_photos;
CREATE POLICY "laundry_photos_insert" ON public.laundry_photos
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((uploader_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_photos_select" ON public.laundry_photos;
CREATE POLICY "laundry_photos_select" ON public.laundry_photos
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((uploader_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_photos.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()))))));

DROP POLICY IF EXISTS "lphoto_insert" ON public.laundry_photos;
CREATE POLICY "lphoto_insert" ON public.laundry_photos
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((uploader_id = (select auth.uid())));

DROP POLICY IF EXISTS "lphoto_select" ON public.laundry_photos;
CREATE POLICY "lphoto_select" ON public.laundry_photos
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((uploader_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_photos.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()))))));

DROP POLICY IF EXISTS "laundry_pricing_write" ON public.laundry_pricing;
CREATE POLICY "laundry_pricing_write" ON public.laundry_pricing
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "lprice_write" ON public.laundry_pricing;
CREATE POLICY "lprice_write" ON public.laundry_pricing
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_docs_select" ON public.laundry_provider_documents;
CREATE POLICY "laundry_docs_select" ON public.laundry_provider_documents
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_documents.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_docs_write" ON public.laundry_provider_documents;
CREATE POLICY "laundry_docs_write" ON public.laundry_provider_documents
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_documents.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "ldoc_select" ON public.laundry_provider_documents;
CREATE POLICY "ldoc_select" ON public.laundry_provider_documents
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_documents.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "ldoc_write" ON public.laundry_provider_documents;
CREATE POLICY "ldoc_write" ON public.laundry_provider_documents
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_documents.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_payouts_select" ON public.laundry_provider_payouts;
CREATE POLICY "laundry_payouts_select" ON public.laundry_provider_payouts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_payouts.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "lpay_select" ON public.laundry_provider_payouts;
CREATE POLICY "lpay_select" ON public.laundry_provider_payouts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_payouts.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_ps_write" ON public.laundry_provider_services;
CREATE POLICY "laundry_ps_write" ON public.laundry_provider_services
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_services.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "lps_write" ON public.laundry_provider_services;
CREATE POLICY "lps_write" ON public.laundry_provider_services
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_provider_services.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "laundry_providers_insert_own" ON public.laundry_providers;
CREATE POLICY "laundry_providers_insert_own" ON public.laundry_providers
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_providers_select_active" ON public.laundry_providers;
CREATE POLICY "laundry_providers_select_active" ON public.laundry_providers
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((is_active = true) OR (user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_providers_update_own" ON public.laundry_providers;
CREATE POLICY "laundry_providers_update_own" ON public.laundry_providers
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "lp_insert" ON public.laundry_providers;
CREATE POLICY "lp_insert" ON public.laundry_providers
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "lp_select" ON public.laundry_providers;
CREATE POLICY "lp_select" ON public.laundry_providers
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((is_active = true) OR (user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "lp_update" ON public.laundry_providers;
CREATE POLICY "lp_update" ON public.laundry_providers
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_reviews_insert_customer" ON public.laundry_reviews;
CREATE POLICY "laundry_reviews_insert_customer" ON public.laundry_reviews
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_reviews_update_provider_response" ON public.laundry_reviews;
CREATE POLICY "laundry_reviews_update_provider_response" ON public.laundry_reviews
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_reviews.provider_id) AND (laundry_providers.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "lr_insert" ON public.laundry_reviews;
CREATE POLICY "lr_insert" ON public.laundry_reviews
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "lr_update" ON public.laundry_reviews;
CREATE POLICY "lr_update" ON public.laundry_reviews
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM laundry_providers
  WHERE ((laundry_providers.id = laundry_reviews.provider_id) AND (laundry_providers.user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "laundry_status_history_select" ON public.laundry_status_history;
CREATE POLICY "laundry_status_history_select" ON public.laundry_status_history
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_status_history.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR (EXISTS ( SELECT 1
           FROM laundry_driver_assignments
          WHERE ((laundry_driver_assignments.booking_id = b.id) AND (laundry_driver_assignments.driver_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "lsh_insert_system" ON public.laundry_status_history;
CREATE POLICY "lsh_insert_system" ON public.laundry_status_history
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_status_history.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "lsh_select" ON public.laundry_status_history;
CREATE POLICY "lsh_select" ON public.laundry_status_history
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_status_history.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "laundry_res_select" ON public.laundry_wallet_reservations;
CREATE POLICY "laundry_res_select" ON public.laundry_wallet_reservations
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((customer_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "laundry_weights_insert_provider" ON public.laundry_weights;
CREATE POLICY "laundry_weights_insert_provider" ON public.laundry_weights
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM (laundry_bookings b
     JOIN laundry_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = laundry_weights.booking_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "laundry_weights_select" ON public.laundry_weights;
CREATE POLICY "laundry_weights_select" ON public.laundry_weights
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_weights.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "lw_insert" ON public.laundry_weights;
CREATE POLICY "lw_insert" ON public.laundry_weights
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM (laundry_bookings b
     JOIN laundry_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = laundry_weights.booking_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "lw_select" ON public.laundry_weights;
CREATE POLICY "lw_select" ON public.laundry_weights
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM laundry_bookings b
  WHERE ((b.id = laundry_weights.booking_id) AND ((b.customer_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM laundry_providers
          WHERE ((laundry_providers.id = b.provider_id) AND (laundry_providers.user_id = (select auth.uid()))))) OR is_admin())))));

DROP POLICY IF EXISTS "mo_customer_select" ON public.master_orders;
CREATE POLICY "mo_customer_select" ON public.master_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "mo_customer_update" ON public.master_orders;
CREATE POLICY "mo_customer_update" ON public.master_orders
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((customer_id = (select auth.uid())))
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "mo_driver_select" ON public.master_orders;
CREATE POLICY "mo_driver_select" ON public.master_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = (select auth.uid())));

DROP POLICY IF EXISTS "mo_service_role" ON public.master_orders;
CREATE POLICY "mo_service_role" ON public.master_orders
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "meal_plans_admin" ON public.meal_plans;
CREATE POLICY "meal_plans_admin" ON public.meal_plans
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((EXISTS ( SELECT 1
   FROM users
  WHERE ((users.id = (select auth.uid())) AND (users.role = ANY (ARRAY['admin'::text, 'restaurant'::text]))))));

DROP POLICY IF EXISTS "mdeals_owner_write" ON public.membership_deals;
CREATE POLICY "mdeals_owner_write" ON public.membership_deals
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = membership_deals.business_id) AND (r.owner_id = (select auth.uid()))))) OR is_admin()))
  WITH CHECK (((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = membership_deals.business_id) AND (r.owner_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "mdeals_public_read" ON public.membership_deals;
CREATE POLICY "mdeals_public_read" ON public.membership_deals
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((status = 'approved'::text) AND (is_active = true) AND ((start_date IS NULL) OR (start_date <= now())) AND ((end_date IS NULL) OR (end_date >= now()))) OR (EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = membership_deals.business_id) AND (r.owner_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "Restaurant owners can delete sides" ON public.menu_item_sides;
CREATE POLICY "Restaurant owners can delete sides" ON public.menu_item_sides
  AS PERMISSIVE
  FOR DELETE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM (menus m
     JOIN restaurants r ON ((r.id = m.restaurant_id)))
  WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "Restaurant owners can insert sides" ON public.menu_item_sides;
CREATE POLICY "Restaurant owners can insert sides" ON public.menu_item_sides
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM (menus m
     JOIN restaurants r ON ((r.id = m.restaurant_id)))
  WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "Restaurant owners can update sides" ON public.menu_item_sides;
CREATE POLICY "Restaurant owners can update sides" ON public.menu_item_sides
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM (menus m
     JOIN restaurants r ON ((r.id = m.restaurant_id)))
  WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "menu_items_owner_read_write" ON public.menu_items;
CREATE POLICY "menu_items_owner_read_write" ON public.menu_items
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "menu_items_owner_write" ON public.menu_items;
CREATE POLICY "menu_items_owner_write" ON public.menu_items
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = (select auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM restaurants r
  WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "customer_own_order_group" ON public.order_groups;
CREATE POLICY "customer_own_order_group" ON public.order_groups
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "Users can insert order item sides" ON public.order_item_sides;
CREATE POLICY "Users can insert order item sides" ON public.order_item_sides
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM (order_items oi
     JOIN orders o ON ((o.id = oi.order_id)))
  WHERE ((oi.id = order_item_sides.order_item_id) AND (o.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "Users can view their order item sides" ON public.order_item_sides;
CREATE POLICY "Users can view their order item sides" ON public.order_item_sides
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM (order_items oi
     JOIN orders o ON ((o.id = oi.order_id)))
  WHERE ((oi.id = order_item_sides.order_item_id) AND ((o.user_id = (select auth.uid())) OR (EXISTS ( SELECT 1
           FROM restaurants r
          WHERE ((r.id = o.restaurant_id) AND (r.owner_id = (select auth.uid()))))))))));

DROP POLICY IF EXISTS "Service role manages order_scores" ON public.order_scores;
CREATE POLICY "Service role manages order_scores" ON public.order_scores
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "Drivers read own stacks" ON public.order_stacks;
CREATE POLICY "Drivers read own stacks" ON public.order_stacks
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "Service role manages order_stacks" ON public.order_stacks;
CREATE POLICY "Service role manages order_stacks" ON public.order_stacks
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "ose_party_read" ON public.order_status_events;
CREATE POLICY "ose_party_read" ON public.order_status_events
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_status_events.order_id) AND ((o.user_id = (select auth.uid())) OR (o.driver_id = (select auth.uid())) OR (o.restaurant_id IN ( SELECT r.id
           FROM restaurants r
          WHERE (r.owner_id = (select auth.uid())))))))) OR is_admin()));

DROP POLICY IF EXISTS "pkg_locations_customer_select" ON public.package_delivery_locations;
CREATE POLICY "pkg_locations_customer_select" ON public.package_delivery_locations
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM package_delivery_requests pdr
  WHERE ((pdr.id = package_delivery_locations.delivery_request_id) AND ((pdr.customer_id = (select auth.uid())) OR pkg_is_admin())))));

DROP POLICY IF EXISTS "pkg_del_req_customer_insert" ON public.package_delivery_requests;
CREATE POLICY "pkg_del_req_customer_insert" ON public.package_delivery_requests
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "pkg_del_req_customer_select" ON public.package_delivery_requests;
CREATE POLICY "pkg_del_req_customer_select" ON public.package_delivery_requests
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((customer_id = (select auth.uid())) OR pkg_is_admin()));

DROP POLICY IF EXISTS "pkg_records_customer_select" ON public.package_records;
CREATE POLICY "pkg_records_customer_select" ON public.package_records
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((customer_id = (select auth.uid())) OR pkg_is_admin()));

DROP POLICY IF EXISTS "links_insert_own" ON public.parent_student_links;
CREATE POLICY "links_insert_own" ON public.parent_student_links
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((parent_id = (select auth.uid())));

DROP POLICY IF EXISTS "links_update_own" ON public.parent_student_links;
CREATE POLICY "links_update_own" ON public.parent_student_links
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((parent_id = (select auth.uid())))
  WITH CHECK ((parent_id = (select auth.uid())));

DROP POLICY IF EXISTS "links_visible" ON public.parent_student_links;
CREATE POLICY "links_visible" ON public.parent_student_links
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((parent_id = (select auth.uid())) OR (student_id = (select auth.uid()))));

DROP POLICY IF EXISTS "pharmacist_cred_read" ON public.pharmacist_credentials;
CREATE POLICY "pharmacist_cred_read" ON public.pharmacist_credentials
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR can_manage_pharmacy(pharmacy_id)));

DROP POLICY IF EXISTS "pharmacist_cred_self_submit" ON public.pharmacist_credentials;
CREATE POLICY "pharmacist_cred_self_submit" ON public.pharmacist_credentials
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((user_id = (select auth.uid())) OR can_manage_pharmacy(pharmacy_id)));

DROP POLICY IF EXISTS "pharmacist_cred_self_update" ON public.pharmacist_credentials;
CREATE POLICY "pharmacist_cred_self_update" ON public.pharmacist_credentials
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((user_id = (select auth.uid())) OR can_manage_pharmacy(pharmacy_id)))
  WITH CHECK (((user_id = (select auth.uid())) OR can_manage_pharmacy(pharmacy_id)));

DROP POLICY IF EXISTS "pharmacy_consent_own" ON public.pharmacy_consent_records;
CREATE POLICY "pharmacy_consent_own" ON public.pharmacy_consent_records
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_deliveries_read" ON public.pharmacy_deliveries;
CREATE POLICY "pharmacy_deliveries_read" ON public.pharmacy_deliveries
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_pharmacy(pharmacy_id) OR is_admin() OR (EXISTS ( SELECT 1
   FROM pharmacy_orders o
  WHERE ((o.id = pharmacy_deliveries.order_id) AND (o.customer_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "pharmacy_delivery_events_read" ON public.pharmacy_delivery_events;
CREATE POLICY "pharmacy_delivery_events_read" ON public.pharmacy_delivery_events
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_deliveries d
  WHERE ((d.id = pharmacy_delivery_events.delivery_id) AND ((d.driver_id = (select auth.uid())) OR can_manage_pharmacy(d.pharmacy_id) OR is_admin() OR (EXISTS ( SELECT 1
           FROM pharmacy_orders o
          WHERE ((o.id = d.order_id) AND (o.customer_id = (select auth.uid()))))))))));

DROP POLICY IF EXISTS "pharmacy_delivery_verif_read" ON public.pharmacy_delivery_verifications;
CREATE POLICY "pharmacy_delivery_verif_read" ON public.pharmacy_delivery_verifications
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_deliveries d
  WHERE ((d.id = pharmacy_delivery_verifications.delivery_id) AND ((d.driver_id = (select auth.uid())) OR can_manage_pharmacy(d.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_order_items_read" ON public.pharmacy_order_items;
CREATE POLICY "pharmacy_order_items_read" ON public.pharmacy_order_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_orders o
  WHERE ((o.id = pharmacy_order_items.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_pharmacy(o.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_order_hist_read" ON public.pharmacy_order_status_history;
CREATE POLICY "pharmacy_order_hist_read" ON public.pharmacy_order_status_history
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_orders o
  WHERE ((o.id = pharmacy_order_status_history.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_pharmacy(o.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_orders_read" ON public.pharmacy_orders;
CREATE POLICY "pharmacy_orders_read" ON public.pharmacy_orders
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((customer_id = (select auth.uid())) OR can_manage_pharmacy(pharmacy_id) OR is_admin()));

DROP POLICY IF EXISTS "pharmacy_patient_auth_own" ON public.pharmacy_patient_authorizations;
CREATE POLICY "pharmacy_patient_auth_own" ON public.pharmacy_patient_authorizations
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((account_user_id = (select auth.uid())))
  WITH CHECK ((account_user_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_patient_ins_own" ON public.pharmacy_patient_insurance;
CREATE POLICY "pharmacy_patient_ins_own" ON public.pharmacy_patient_insurance
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((account_user_id = (select auth.uid())))
  WITH CHECK ((account_user_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_patients_own" ON public.pharmacy_patient_profiles;
CREATE POLICY "pharmacy_patients_own" ON public.pharmacy_patient_profiles
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((account_user_id = (select auth.uid())))
  WITH CHECK ((account_user_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_payments_read" ON public.pharmacy_payments;
CREATE POLICY "pharmacy_payments_read" ON public.pharmacy_payments
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_orders o
  WHERE ((o.id = pharmacy_payments.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_pharmacy(o.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_rx_docs_own_write" ON public.pharmacy_prescription_documents;
CREATE POLICY "pharmacy_rx_docs_own_write" ON public.pharmacy_prescription_documents
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((EXISTS ( SELECT 1
   FROM pharmacy_prescriptions r
  WHERE ((r.id = pharmacy_prescription_documents.prescription_id) AND (r.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "pharmacy_rx_docs_read" ON public.pharmacy_prescription_documents;
CREATE POLICY "pharmacy_rx_docs_read" ON public.pharmacy_prescription_documents
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_prescriptions r
  WHERE ((r.id = pharmacy_prescription_documents.prescription_id) AND ((r.customer_id = (select auth.uid())) OR ((r.pharmacy_id IS NOT NULL) AND can_manage_pharmacy(r.pharmacy_id)) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_rx_hist_read" ON public.pharmacy_prescription_status_history;
CREATE POLICY "pharmacy_rx_hist_read" ON public.pharmacy_prescription_status_history
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_prescriptions r
  WHERE ((r.id = pharmacy_prescription_status_history.prescription_id) AND ((r.customer_id = (select auth.uid())) OR can_manage_pharmacy(r.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "pharmacy_rx_own_update" ON public.pharmacy_prescriptions;
CREATE POLICY "pharmacy_rx_own_update" ON public.pharmacy_prescriptions
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((customer_id = (select auth.uid())) AND (status = 'draft'::text)))
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_rx_own_write" ON public.pharmacy_prescriptions;
CREATE POLICY "pharmacy_rx_own_write" ON public.pharmacy_prescriptions
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((customer_id = (select auth.uid())));

DROP POLICY IF EXISTS "pharmacy_rx_read" ON public.pharmacy_prescriptions;
CREATE POLICY "pharmacy_rx_read" ON public.pharmacy_prescriptions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((customer_id = (select auth.uid())) OR ((pharmacy_id IS NOT NULL) AND can_manage_pharmacy(pharmacy_id)) OR is_admin()));

DROP POLICY IF EXISTS "pharmacy_quote_items_read" ON public.pharmacy_quote_items;
CREATE POLICY "pharmacy_quote_items_read" ON public.pharmacy_quote_items
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_quotes q
  WHERE ((q.id = pharmacy_quote_items.quote_id) AND (can_manage_pharmacy(q.pharmacy_id) OR is_admin() OR (EXISTS ( SELECT 1
           FROM pharmacy_prescriptions r
          WHERE ((r.id = q.prescription_id) AND (r.customer_id = (select auth.uid()))))))))));

DROP POLICY IF EXISTS "pharmacy_quote_versions_read" ON public.pharmacy_quote_versions;
CREATE POLICY "pharmacy_quote_versions_read" ON public.pharmacy_quote_versions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_quotes q
  WHERE ((q.id = pharmacy_quote_versions.quote_id) AND (can_manage_pharmacy(q.pharmacy_id) OR is_admin() OR (EXISTS ( SELECT 1
           FROM pharmacy_prescriptions r
          WHERE ((r.id = q.prescription_id) AND (r.customer_id = (select auth.uid()))))))))));

DROP POLICY IF EXISTS "pharmacy_quotes_read" ON public.pharmacy_quotes;
CREATE POLICY "pharmacy_quotes_read" ON public.pharmacy_quotes
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_pharmacy(pharmacy_id) OR is_admin() OR (EXISTS ( SELECT 1
   FROM pharmacy_prescriptions r
  WHERE ((r.id = pharmacy_quotes.prescription_id) AND (r.customer_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "pharmacy_refunds_read" ON public.pharmacy_refunds;
CREATE POLICY "pharmacy_refunds_read" ON public.pharmacy_refunds
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM pharmacy_orders o
  WHERE ((o.id = pharmacy_refunds.order_id) AND ((o.customer_id = (select auth.uid())) OR can_manage_pharmacy(o.pharmacy_id) OR is_admin())))));

DROP POLICY IF EXISTS "self_select_own_birthday_promo" ON public.promo_codes;
CREATE POLICY "self_select_own_birthday_promo" ON public.promo_codes
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM birthday_rewards br
  WHERE ((br.promo_code_id = promo_codes.id) AND (br.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "rrp_read_all" ON public.referral_reward_policies;
CREATE POLICY "rrp_read_all" ON public.referral_reward_policies
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) IS NOT NULL));

DROP POLICY IF EXISTS "refunds_insert" ON public.refunds;
CREATE POLICY "refunds_insert" ON public.refunds
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "refunds_select" ON public.refunds;
CREATE POLICY "refunds_select" ON public.refunds
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "owner_insert_restaurant_docs" ON public.restaurant_documents;
CREATE POLICY "owner_insert_restaurant_docs" ON public.restaurant_documents
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((restaurant_id IN ( SELECT restaurants.id
   FROM restaurants
  WHERE (restaurants.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "owner_read_own_restaurant_docs" ON public.restaurant_documents;
CREATE POLICY "owner_read_own_restaurant_docs" ON public.restaurant_documents
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_id IN ( SELECT restaurants.id
   FROM restaurants
  WHERE (restaurants.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "owner_update_restaurant_docs" ON public.restaurant_documents;
CREATE POLICY "owner_update_restaurant_docs" ON public.restaurant_documents
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((restaurant_id IN ( SELECT restaurants.id
   FROM restaurants
  WHERE (restaurants.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "rois_access" ON public.restaurant_order_item_sides;
CREATE POLICY "rois_access" ON public.restaurant_order_item_sides
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_order_item_id IN ( SELECT roi.id
   FROM ((restaurant_order_items roi
     JOIN restaurant_orders ro ON ((roi.restaurant_order_id = ro.id)))
     JOIN master_orders mo ON ((ro.master_order_id = mo.id)))
  WHERE ((mo.customer_id = (select auth.uid())) OR (mo.driver_id = (select auth.uid())) OR (ro.restaurant_id IN ( SELECT restaurants.id
           FROM restaurants
          WHERE (restaurants.owner_id = (select auth.uid()))))))));

DROP POLICY IF EXISTS "rois_service_role" ON public.restaurant_order_item_sides;
CREATE POLICY "rois_service_role" ON public.restaurant_order_item_sides
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "roi_customer_select" ON public.restaurant_order_items;
CREATE POLICY "roi_customer_select" ON public.restaurant_order_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_order_id IN ( SELECT ro.id
   FROM (restaurant_orders ro
     JOIN master_orders mo ON ((ro.master_order_id = mo.id)))
  WHERE (mo.customer_id = (select auth.uid())))));

DROP POLICY IF EXISTS "roi_driver_select" ON public.restaurant_order_items;
CREATE POLICY "roi_driver_select" ON public.restaurant_order_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_order_id IN ( SELECT ro.id
   FROM (restaurant_orders ro
     JOIN master_orders mo ON ((ro.master_order_id = mo.id)))
  WHERE (mo.driver_id = (select auth.uid())))));

DROP POLICY IF EXISTS "roi_restaurant_select" ON public.restaurant_order_items;
CREATE POLICY "roi_restaurant_select" ON public.restaurant_order_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((restaurant_order_id IN ( SELECT ro.id
   FROM (restaurant_orders ro
     JOIN restaurants r ON ((ro.restaurant_id = r.id)))
  WHERE (r.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "roi_service_role" ON public.restaurant_order_items;
CREATE POLICY "roi_service_role" ON public.restaurant_order_items
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "ro_customer_select" ON public.restaurant_orders;
CREATE POLICY "ro_customer_select" ON public.restaurant_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((master_order_id IN ( SELECT master_orders.id
   FROM master_orders
  WHERE (master_orders.customer_id = (select auth.uid())))));

DROP POLICY IF EXISTS "ro_customer_update" ON public.restaurant_orders;
CREATE POLICY "ro_customer_update" ON public.restaurant_orders
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((master_order_id IN ( SELECT master_orders.id
   FROM master_orders
  WHERE (master_orders.customer_id = (select auth.uid())))))
  WITH CHECK ((master_order_id IN ( SELECT master_orders.id
   FROM master_orders
  WHERE (master_orders.customer_id = (select auth.uid())))));

DROP POLICY IF EXISTS "ro_driver_select" ON public.restaurant_orders;
CREATE POLICY "ro_driver_select" ON public.restaurant_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((master_order_id IN ( SELECT master_orders.id
   FROM master_orders
  WHERE (master_orders.driver_id = (select auth.uid())))));

DROP POLICY IF EXISTS "ro_restaurant_all" ON public.restaurant_orders;
CREATE POLICY "ro_restaurant_all" ON public.restaurant_orders
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((restaurant_id IN ( SELECT restaurants.id
   FROM restaurants
  WHERE (restaurants.owner_id = (select auth.uid())))));

DROP POLICY IF EXISTS "ro_service_role" ON public.restaurant_orders;
CREATE POLICY "ro_service_role" ON public.restaurant_orders
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "Service role manages prep stats" ON public.restaurant_prep_stats;
CREATE POLICY "Service role manages prep stats" ON public.restaurant_prep_stats
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "rstaff_select" ON public.restaurant_staff;
CREATE POLICY "rstaff_select" ON public.restaurant_staff
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_restaurant_staff(restaurant_id) OR (user_id = (select auth.uid()))));

DROP POLICY IF EXISTS "owners can insert own restaurant" ON public.restaurants;
CREATE POLICY "owners can insert own restaurant" ON public.restaurants
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((owner_id = (select auth.uid())));

DROP POLICY IF EXISTS "owners can update own restaurant" ON public.restaurants;
CREATE POLICY "owners can update own restaurant" ON public.restaurants
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((owner_id = (select auth.uid())));

DROP POLICY IF EXISTS "owners_insert_restaurants" ON public.restaurants;
CREATE POLICY "owners_insert_restaurants" ON public.restaurants
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((owner_id = (select auth.uid())) OR current_user_is_admin()));

DROP POLICY IF EXISTS "owners_update_restaurants" ON public.restaurants;
CREATE POLICY "owners_update_restaurants" ON public.restaurants
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((owner_id = (select auth.uid())) OR current_user_is_admin()))
  WITH CHECK (((owner_id = (select auth.uid())) OR current_user_is_admin()));

DROP POLICY IF EXISTS "public_read_restaurants" ON public.restaurants;
CREATE POLICY "public_read_restaurants" ON public.restaurants
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((COALESCE(is_open, true) = true) OR (owner_id = (select auth.uid())) OR current_user_is_admin()));

DROP POLICY IF EXISTS "restaurants insert own" ON public.restaurants;
CREATE POLICY "restaurants insert own" ON public.restaurants
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = owner_id));

DROP POLICY IF EXISTS "restaurants read public" ON public.restaurants;
CREATE POLICY "restaurants read public" ON public.restaurants
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((is_verified = true) OR ((select auth.uid()) = owner_id)));

DROP POLICY IF EXISTS "restaurants update own" ON public.restaurants;
CREATE POLICY "restaurants update own" ON public.restaurants
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((select auth.uid()) = owner_id));

DROP POLICY IF EXISTS "restaurants_owner_insert" ON public.restaurants;
CREATE POLICY "restaurants_owner_insert" ON public.restaurants
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = owner_id));

DROP POLICY IF EXISTS "restaurants_owner_read_write" ON public.restaurants;
CREATE POLICY "restaurants_owner_read_write" ON public.restaurants
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((owner_id = (select auth.uid())))
  WITH CHECK ((owner_id = (select auth.uid())));

DROP POLICY IF EXISTS "restaurants_owner_update" ON public.restaurants;
CREATE POLICY "restaurants_owner_update" ON public.restaurants
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((select auth.uid()) = owner_id));

DROP POLICY IF EXISTS "restaurants_public_read" ON public.restaurants;
CREATE POLICY "restaurants_public_read" ON public.restaurants
  AS PERMISSIVE
  FOR SELECT
  TO anon, authenticated
  USING (((is_verified = true) OR ((select auth.uid()) = owner_id)));

DROP POLICY IF EXISTS "Admins view all requests" ON public.ride_driver_requests;
CREATE POLICY "Admins view all requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Customers view ride requests" ON public.ride_driver_requests;
CREATE POLICY "Customers view ride requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((ride_customer_id(ride_id) = (select auth.uid())));

DROP POLICY IF EXISTS "Drivers delete own requests" ON public.ride_driver_requests;
CREATE POLICY "Drivers delete own requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR DELETE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_driver_requests.driver_id)))));

DROP POLICY IF EXISTS "Drivers insert own requests" ON public.ride_driver_requests;
CREATE POLICY "Drivers insert own requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_driver_requests.driver_id)))));

DROP POLICY IF EXISTS "Drivers respond to requests" ON public.ride_driver_requests;
CREATE POLICY "Drivers respond to requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_driver_requests.driver_id)))));

DROP POLICY IF EXISTS "Drivers view own requests" ON public.ride_driver_requests;
CREATE POLICY "Drivers view own requests" ON public.ride_driver_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_driver_requests.driver_id)))));

DROP POLICY IF EXISTS "Admins view all locations" ON public.ride_locations;
CREATE POLICY "Admins view all locations" ON public.ride_locations
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Customers view ride locations" ON public.ride_locations;
CREATE POLICY "Customers view ride locations" ON public.ride_locations
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM ride_requests
  WHERE ((ride_requests.id = ride_locations.ride_id) AND (ride_requests.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "Drivers insert own location" ON public.ride_locations;
CREATE POLICY "Drivers insert own location" ON public.ride_locations
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_locations.driver_id)))));

DROP POLICY IF EXISTS "Drivers update own location" ON public.ride_locations;
CREATE POLICY "Drivers update own location" ON public.ride_locations
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_locations.driver_id)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_locations.driver_id)))));

DROP POLICY IF EXISTS "Drivers view own locations" ON public.ride_locations;
CREATE POLICY "Drivers view own locations" ON public.ride_locations
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_locations.driver_id)))));

DROP POLICY IF EXISTS "Admins view all messages" ON public.ride_messages;
CREATE POLICY "Admins view all messages" ON public.ride_messages
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Participants send ride messages" ON public.ride_messages;
CREATE POLICY "Participants send ride messages" ON public.ride_messages
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = sender_id));

DROP POLICY IF EXISTS "Participants view ride messages" ON public.ride_messages;
CREATE POLICY "Participants view ride messages" ON public.ride_messages
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = sender_id) OR ((select auth.uid()) = receiver_id)));

DROP POLICY IF EXISTS "Receivers mark messages read" ON public.ride_messages;
CREATE POLICY "Receivers mark messages read" ON public.ride_messages
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((select auth.uid()) = receiver_id))
  WITH CHECK (((select auth.uid()) = receiver_id));

DROP POLICY IF EXISTS "Admins update pricing settings" ON public.ride_pricing_settings;
CREATE POLICY "Admins update pricing settings" ON public.ride_pricing_settings
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Admins update all rides" ON public.ride_requests;
CREATE POLICY "Admins update all rides" ON public.ride_requests
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Admins view all rides" ON public.ride_requests;
CREATE POLICY "Admins view all rides" ON public.ride_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text));

DROP POLICY IF EXISTS "Customers cancel own rides" ON public.ride_requests;
CREATE POLICY "Customers cancel own rides" ON public.ride_requests
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((((select auth.uid()) = customer_id) AND (ride_status <> ALL (ARRAY['ride_started'::text, 'ride_completed'::text, 'cancelled'::text]))))
  WITH CHECK ((((select auth.uid()) = customer_id) AND (ride_status = 'cancelled'::text)));

DROP POLICY IF EXISTS "Customers create ride requests" ON public.ride_requests;
CREATE POLICY "Customers create ride requests" ON public.ride_requests
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((((select auth.uid()) = customer_id) AND (( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = ANY (ARRAY['user'::text, 'customer'::text]))));

DROP POLICY IF EXISTS "Customers rate completed rides" ON public.ride_requests;
CREATE POLICY "Customers rate completed rides" ON public.ride_requests
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((((select auth.uid()) = customer_id) AND (ride_status = 'ride_completed'::text)))
  WITH CHECK ((((select auth.uid()) = customer_id) AND (ride_status = 'ride_completed'::text)));

DROP POLICY IF EXISTS "Customers view own rides" ON public.ride_requests;
CREATE POLICY "Customers view own rides" ON public.ride_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = customer_id) OR (EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_requests.driver_id)))) OR (( SELECT users.role
   FROM users
  WHERE (users.id = (select auth.uid()))) = 'admin'::text)));

DROP POLICY IF EXISTS "Drivers update assigned rides" ON public.ride_requests;
CREATE POLICY "Drivers update assigned rides" ON public.ride_requests
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_requests.driver_id)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_requests.driver_id)))));

DROP POLICY IF EXISTS "Drivers view assigned rides" ON public.ride_requests;
CREATE POLICY "Drivers view assigned rides" ON public.ride_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM drivers
  WHERE ((drivers.user_id = (select auth.uid())) AND (drivers.id = ride_requests.driver_id)))));

DROP POLICY IF EXISTS "Drivers view rides with pending request" ON public.ride_requests;
CREATE POLICY "Drivers view rides with pending request" ON public.ride_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM (ride_driver_requests rdr
     JOIN drivers d ON ((d.id = rdr.driver_id)))
  WHERE ((rdr.ride_id = ride_requests.id) AND (d.user_id = (select auth.uid())) AND (rdr.status = ANY (ARRAY['pending'::text, 'offered'::text]))))));

DROP POLICY IF EXISTS "sbi_insert_own" ON public.service_booking_items;
CREATE POLICY "sbi_insert_own" ON public.service_booking_items
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((EXISTS ( SELECT 1
   FROM car_service_bookings b
  WHERE ((b.id = service_booking_items.booking_id) AND (b.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "sbi_select_customer" ON public.service_booking_items;
CREATE POLICY "sbi_select_customer" ON public.service_booking_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM car_service_bookings b
  WHERE ((b.id = service_booking_items.booking_id) AND (b.customer_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "sbi_select_provider" ON public.service_booking_items;
CREATE POLICY "sbi_select_provider" ON public.service_booking_items
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM (car_service_bookings b
     JOIN car_service_providers p ON ((p.id = b.provider_id)))
  WHERE ((b.id = service_booking_items.booking_id) AND (p.user_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "user_insert_own_session" ON public.sessions;
CREATE POLICY "user_insert_own_session" ON public.sessions
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "cashmove_select" ON public.shift_cash_movements;
CREATE POLICY "cashmove_select" ON public.shift_cash_movements
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((can_manage_restaurant_staff(restaurant_id) OR (EXISTS ( SELECT 1
   FROM cashier_shifts s
  WHERE ((s.id = shift_cash_movements.shift_id) AND (s.cashier_user_id = (select auth.uid())))))));

DROP POLICY IF EXISTS "service_role_write_webhook_events" ON public.stripe_webhook_events;
CREATE POLICY "service_role_write_webhook_events" ON public.stripe_webhook_events
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "student_delivery_confirmations_read" ON public.student_delivery_confirmations;
CREATE POLICY "student_delivery_confirmations_read" ON public.student_delivery_confirmations
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((current_user_is_admin() OR (driver_id = (select auth.uid()))));

DROP POLICY IF EXISTS "student_profiles_visible" ON public.student_profiles;
CREATE POLICY "student_profiles_visible" ON public.student_profiles
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR (EXISTS ( SELECT 1
   FROM parent_student_links l
  WHERE ((l.student_id = student_profiles.user_id) AND (l.parent_id = (select auth.uid())) AND (l.status = 'active'::text))))));

DROP POLICY IF EXISTS "student_verification_audit_read" ON public.student_verification_audit;
CREATE POLICY "student_verification_audit_read" ON public.student_verification_audit
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((student_id = (select auth.uid())) OR current_user_is_admin() OR (EXISTS ( SELECT 1
   FROM parent_student_links l
  WHERE ((l.student_id = student_verification_audit.student_id) AND (l.parent_id = (select auth.uid())) AND (l.status = 'active'::text))))));

DROP POLICY IF EXISTS "typing_delete" ON public.typing_indicators;
CREATE POLICY "typing_delete" ON public.typing_indicators
  AS PERMISSIVE
  FOR DELETE
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "typing_select" ON public.typing_indicators;
CREATE POLICY "typing_select" ON public.typing_indicators
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((conversation_id IN ( SELECT conversations.id
   FROM conversations
  WHERE ((select auth.uid()) = ANY (conversations.participant_ids)))));

DROP POLICY IF EXISTS "typing_update" ON public.typing_indicators;
CREATE POLICY "typing_update" ON public.typing_indicators
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "typing_upsert" ON public.typing_indicators;
CREATE POLICY "typing_upsert" ON public.typing_indicators
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "car_fav_owner" ON public.user_favorite_car_providers;
CREATE POLICY "car_fav_owner" ON public.user_favorite_car_providers
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "laundry_fav_owner" ON public.user_favorite_laundry_providers;
CREATE POLICY "laundry_fav_owner" ON public.user_favorite_laundry_providers
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "Service role manages zones" ON public.zones;
CREATE POLICY "Service role manages zones" ON public.zones
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

NOTIFY pgrst, 'reload schema';
COMMIT;
