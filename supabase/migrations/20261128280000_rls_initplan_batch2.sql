-- Database linter fix (Supabase advisor 0003_auth_rls_initplan) - BATCH 2.
-- Wraps auth.uid()/auth.role()/auth.jwt() as (select ...) so each is evaluated
-- once per query, not per row. Authorization logic byte-for-byte identical
-- (pure performance). 138 policies across 65 customer/wallet/loyalty/driver/
-- earnings/payout tables. Verified in BEGIN..ROLLBACK (unwrap self-diff) before
-- the real apply. Atomic.
-- ============================================================

BEGIN;

DROP POLICY IF EXISTS "users_own_recommendations" ON public.ai_recommendations;
CREATE POLICY "users_own_recommendations" ON public.ai_recommendations
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "Users see own AI sessions" ON public.ai_voice_sessions;
CREATE POLICY "Users see own AI sessions" ON public.ai_voice_sessions
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "ai_voice_sessions_owner_read" ON public.ai_voice_sessions;
CREATE POLICY "ai_voice_sessions_owner_read" ON public.ai_voice_sessions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "apology_log_self_read" ON public.apology_coupon_log;
CREATE POLICY "apology_log_self_read" ON public.apology_coupon_log
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "birthday_change_log_self_read" ON public.birthday_change_log;
CREATE POLICY "birthday_change_log_self_read" ON public.birthday_change_log
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "birthday_rewards_self_read" ON public.birthday_rewards;
CREATE POLICY "birthday_rewards_self_read" ON public.birthday_rewards
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_verifications" ON public.card_verifications;
CREATE POLICY "users_read_own_verifications" ON public.card_verifications
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "chat_access" ON public.chat_messages;
CREATE POLICY "chat_access" ON public.chat_messages
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((sender_id = (select auth.uid())));

DROP POLICY IF EXISTS "chat_insert_own" ON public.chat_messages;
CREATE POLICY "chat_insert_own" ON public.chat_messages
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((sender_id = (select auth.uid())) AND ((order_id IN ( SELECT orders.id
   FROM orders
  WHERE ((orders.user_id = (select auth.uid())) OR (orders.driver_id = (select auth.uid())) OR (orders.restaurant_id IN ( SELECT restaurants.id
           FROM restaurants
          WHERE (restaurants.owner_id = (select auth.uid()))))))) OR is_admin())));

DROP POLICY IF EXISTS "chat_read_order_messages" ON public.chat_messages;
CREATE POLICY "chat_read_order_messages" ON public.chat_messages
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((order_id IN ( SELECT orders.id
   FROM orders
  WHERE ((orders.user_id = (select auth.uid())) OR (orders.driver_id = ( SELECT drivers.id
           FROM drivers
          WHERE (drivers.user_id = (select auth.uid()))))))));

DROP POLICY IF EXISTS "chat_select_own" ON public.chat_messages;
CREATE POLICY "chat_select_own" ON public.chat_messages
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((sender_id = (select auth.uid())) OR (order_id IN ( SELECT orders.id
   FROM orders
  WHERE ((orders.user_id = (select auth.uid())) OR (orders.driver_id = (select auth.uid())) OR (orders.restaurant_id IN ( SELECT restaurants.id
           FROM restaurants
          WHERE (restaurants.owner_id = (select auth.uid()))))))) OR ((ride_id IS NOT NULL) AND (ride_id IN ( SELECT rr.id
   FROM (ride_requests rr
     LEFT JOIN drivers d ON ((d.id = rr.driver_id)))
  WHERE ((rr.customer_id = (select auth.uid())) OR (d.user_id = (select auth.uid())))))) OR is_admin()));

DROP POLICY IF EXISTS "concierge_drafts_own" ON public.concierge_cart_drafts;
CREATE POLICY "concierge_drafts_own" ON public.concierge_cart_drafts
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "concierge_sessions_own" ON public.concierge_sessions;
CREATE POLICY "concierge_sessions_own" ON public.concierge_sessions
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_carts_own" ON public.customer_carts;
CREATE POLICY "customer_carts_own" ON public.customer_carts
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "cmem_read" ON public.customer_memberships;
CREATE POLICY "cmem_read" ON public.customer_memberships
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "customer_vehicles_insert_own" ON public.customer_vehicles;
CREATE POLICY "customer_vehicles_insert_own" ON public.customer_vehicles
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = customer_id));

DROP POLICY IF EXISTS "customer_vehicles_select_own" ON public.customer_vehicles;
CREATE POLICY "customer_vehicles_select_own" ON public.customer_vehicles
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = customer_id) AND (is_active = true)));

DROP POLICY IF EXISTS "customer_vehicles_update_own" ON public.customer_vehicles;
CREATE POLICY "customer_vehicles_update_own" ON public.customer_vehicles
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((select auth.uid()) = customer_id));

DROP POLICY IF EXISTS "driver_consents_own_read" ON public.driver_consents;
CREATE POLICY "driver_consents_own_read" ON public.driver_consents
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_consents_own_update" ON public.driver_consents;
CREATE POLICY "driver_consents_own_update" ON public.driver_consents
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_consents_own_upsert" ON public.driver_consents;
CREATE POLICY "driver_consents_own_upsert" ON public.driver_consents
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_consents_own_write" ON public.driver_consents;
CREATE POLICY "driver_consents_own_write" ON public.driver_consents
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "drivers_insert_own_declines" ON public.driver_declined_orders;
CREATE POLICY "drivers_insert_own_declines" ON public.driver_declined_orders
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "drivers_select_own_declines" ON public.driver_declined_orders;
CREATE POLICY "drivers_select_own_declines" ON public.driver_declined_orders
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "drivers_update_own_declines" ON public.driver_declined_orders;
CREATE POLICY "drivers_update_own_declines" ON public.driver_declined_orders
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))))
  WITH CHECK ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "Drivers read own earnings" ON public.driver_earnings;
CREATE POLICY "Drivers read own earnings" ON public.driver_earnings
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "Service role manages driver_earnings" ON public.driver_earnings;
CREATE POLICY "Service role manages driver_earnings" ON public.driver_earnings
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "driver_identity_docs_own_read" ON public.driver_identity_documents;
CREATE POLICY "driver_identity_docs_own_read" ON public.driver_identity_documents
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_identity_docs_own_update" ON public.driver_identity_documents;
CREATE POLICY "driver_identity_docs_own_update" ON public.driver_identity_documents
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_identity_docs_own_write" ON public.driver_identity_documents;
CREATE POLICY "driver_identity_docs_own_write" ON public.driver_identity_documents
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_insurance_own_read" ON public.driver_insurance;
CREATE POLICY "driver_insurance_own_read" ON public.driver_insurance
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_insurance_own_update" ON public.driver_insurance;
CREATE POLICY "driver_insurance_own_update" ON public.driver_insurance
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_insurance_own_write" ON public.driver_insurance;
CREATE POLICY "driver_insurance_own_write" ON public.driver_insurance
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_licenses_own_read" ON public.driver_licenses;
CREATE POLICY "driver_licenses_own_read" ON public.driver_licenses
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_licenses_own_update" ON public.driver_licenses;
CREATE POLICY "driver_licenses_own_update" ON public.driver_licenses
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_licenses_own_write" ON public.driver_licenses;
CREATE POLICY "driver_licenses_own_write" ON public.driver_licenses
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "drivers_read_own_payout_methods" ON public.driver_payout_methods;
CREATE POLICY "drivers_read_own_payout_methods" ON public.driver_payout_methods
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "service_role_manage_payout_methods" ON public.driver_payout_methods;
CREATE POLICY "service_role_manage_payout_methods" ON public.driver_payout_methods
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "dpe_driver_read" ON public.driver_priority_events;
CREATE POLICY "dpe_driver_read" ON public.driver_priority_events
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM drivers d
  WHERE ((d.id = driver_priority_events.driver_id) AND (d.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "Drivers read own stats" ON public.driver_stats;
CREATE POLICY "Drivers read own stats" ON public.driver_stats
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id IN ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid())))));

DROP POLICY IF EXISTS "Service role manages driver_stats" ON public.driver_stats;
CREATE POLICY "Service role manages driver_stats" ON public.driver_stats
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "drivers_read_own_transactions" ON public.driver_transactions;
CREATE POLICY "drivers_read_own_transactions" ON public.driver_transactions
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "service_role_manage_transactions" ON public.driver_transactions;
CREATE POLICY "service_role_manage_transactions" ON public.driver_transactions
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "driver_vehicles_own_read" ON public.driver_vehicles;
CREATE POLICY "driver_vehicles_own_read" ON public.driver_vehicles
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_vehicles_own_update" ON public.driver_vehicles;
CREATE POLICY "driver_vehicles_own_update" ON public.driver_vehicles
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_vehicles_own_write" ON public.driver_vehicles;
CREATE POLICY "driver_vehicles_own_write" ON public.driver_vehicles
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "driver_logs_own_read" ON public.driver_verification_logs;
CREATE POLICY "driver_logs_own_read" ON public.driver_verification_logs
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "drivers can insert own profile" ON public.drivers;
CREATE POLICY "drivers can insert own profile" ON public.drivers
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "drivers can read own profile" ON public.drivers;
CREATE POLICY "drivers can read own profile" ON public.drivers
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "drivers can update own profile" ON public.drivers;
CREATE POLICY "drivers can update own profile" ON public.drivers
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "drivers insert own" ON public.drivers;
CREATE POLICY "drivers insert own" ON public.drivers
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "drivers read own" ON public.drivers;
CREATE POLICY "drivers read own" ON public.drivers
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "drivers update own" ON public.drivers;
CREATE POLICY "drivers update own" ON public.drivers
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "drivers_own_submit_application" ON public.drivers;
CREATE POLICY "drivers_own_submit_application" ON public.drivers
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())))
  WITH CHECK (((user_id = (select auth.uid())) AND (driver_status = ANY (ARRAY['draft'::text, 'pending_review'::text]))));

DROP POLICY IF EXISTS "drivers_self_insert" ON public.drivers;
CREATE POLICY "drivers_self_insert" ON public.drivers
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "drivers_self_read_write" ON public.drivers;
CREATE POLICY "drivers_self_read_write" ON public.drivers
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "drivers_self_select" ON public.drivers;
CREATE POLICY "drivers_self_select" ON public.drivers
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "drivers_self_update" ON public.drivers;
CREATE POLICY "drivers_self_update" ON public.drivers
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "users_insert_own_earning_account" ON public.earning_accounts;
CREATE POLICY "users_insert_own_earning_account" ON public.earning_accounts
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_earning_account" ON public.earning_accounts;
CREATE POLICY "users_read_own_earning_account" ON public.earning_accounts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_update_own_earning_account" ON public.earning_accounts;
CREATE POLICY "users_update_own_earning_account" ON public.earning_accounts
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_earning_txns" ON public.earning_transactions;
CREATE POLICY "users_read_own_earning_txns" ON public.earning_transactions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "service_role_write_earnings" ON public.earnings_ledger;
CREATE POLICY "service_role_write_earnings" ON public.earnings_ledger
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_earnings" ON public.earnings_ledger;
CREATE POLICY "users_read_own_earnings" ON public.earnings_ledger
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = user_id) OR is_admin()));

DROP POLICY IF EXISTS "users_manage_own_favorites" ON public.favorites;
CREATE POLICY "users_manage_own_favorites" ON public.favorites
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "restaurant_select_customer_loyalty" ON public.loyalty_accounts;
CREATE POLICY "restaurant_select_customer_loyalty" ON public.loyalty_accounts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM (orders o
     JOIN restaurants r ON ((r.id = o.restaurant_id)))
  WHERE ((o.user_id = loyalty_accounts.user_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "users_insert_own_loyalty_account" ON public.loyalty_accounts;
CREATE POLICY "users_insert_own_loyalty_account" ON public.loyalty_accounts
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_own_loyalty" ON public.loyalty_accounts;
CREATE POLICY "users_own_loyalty" ON public.loyalty_accounts
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_select_own_loyalty_account" ON public.loyalty_accounts;
CREATE POLICY "users_select_own_loyalty_account" ON public.loyalty_accounts
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "restaurant_select_order_loyalty_txns" ON public.loyalty_transactions;
CREATE POLICY "restaurant_select_order_loyalty_txns" ON public.loyalty_transactions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((EXISTS ( SELECT 1
   FROM (orders o
     JOIN restaurants r ON ((r.id = o.restaurant_id)))
  WHERE ((o.id = loyalty_transactions.order_id) AND (r.owner_id = (select auth.uid()))))));

DROP POLICY IF EXISTS "users_own_loyalty_tx" ON public.loyalty_transactions;
CREATE POLICY "users_own_loyalty_tx" ON public.loyalty_transactions
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_select_own_loyalty_transactions" ON public.loyalty_transactions;
CREATE POLICY "users_select_own_loyalty_transactions" ON public.loyalty_transactions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "mvouchers_read" ON public.membership_vouchers;
CREATE POLICY "mvouchers_read" ON public.membership_vouchers
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "notifications_self_read" ON public.notifications;
CREATE POLICY "notifications_self_read" ON public.notifications
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "users_select_own_notifications" ON public.notifications;
CREATE POLICY "users_select_own_notifications" ON public.notifications
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "users_update_own_notifications" ON public.notifications;
CREATE POLICY "users_update_own_notifications" ON public.notifications
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((select auth.uid()) = user_id))
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "issues_insert_own" ON public.order_issues;
CREATE POLICY "issues_insert_own" ON public.order_issues
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "issues_select_own" ON public.order_issues;
CREATE POLICY "issues_select_own" ON public.order_issues
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "users_own_issues" ON public.order_issues;
CREATE POLICY "users_own_issues" ON public.order_issues
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "loyalty_streak_select_own" ON public.order_loyalty_streaks;
CREATE POLICY "loyalty_streak_select_own" ON public.order_loyalty_streaks
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "omd_read" ON public.order_membership_discounts;
CREATE POLICY "omd_read" ON public.order_membership_discounts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.id = order_membership_discounts.order_id) AND (o.user_id = (select auth.uid()))))) OR is_admin()));

DROP POLICY IF EXISTS "drivers_read_own_payouts" ON public.payout_history;
CREATE POLICY "drivers_read_own_payouts" ON public.payout_history
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((driver_id = ( SELECT drivers.id
   FROM drivers
  WHERE (drivers.user_id = (select auth.uid()))
 LIMIT 1)));

DROP POLICY IF EXISTS "service_role_manage_payouts" ON public.payout_history;
CREATE POLICY "service_role_manage_payouts" ON public.payout_history
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "service_role_write_ledger_entries" ON public.payout_request_ledger_entries;
CREATE POLICY "service_role_write_ledger_entries" ON public.payout_request_ledger_entries
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_ledger_entries" ON public.payout_request_ledger_entries;
CREATE POLICY "users_read_own_ledger_entries" ON public.payout_request_ledger_entries
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((EXISTS ( SELECT 1
   FROM stripe_payout_requests pr
  WHERE ((pr.id = payout_request_ledger_entries.payout_request_id) AND ((pr.user_id = (select auth.uid())) OR is_admin())))));

DROP POLICY IF EXISTS "Users can request payouts" ON public.payout_requests;
CREATE POLICY "Users can request payouts" ON public.payout_requests
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((requester_id = (select auth.uid())));

DROP POLICY IF EXISTS "Users can view own payouts" ON public.payout_requests;
CREATE POLICY "Users can view own payouts" ON public.payout_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((requester_id = (select auth.uid())));

DROP POLICY IF EXISTS "ra_self_select" ON public.referral_attributions;
CREATE POLICY "ra_self_select" ON public.referral_attributions
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((purchaser_id = (select auth.uid())) OR (referrer_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "rcu_self_select" ON public.referral_cap_usage;
CREATE POLICY "rcu_self_select" ON public.referral_cap_usage
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((earner_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "referral_monthly_awards_own" ON public.referral_monthly_awards;
CREATE POLICY "referral_monthly_awards_own" ON public.referral_monthly_awards
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((referrer_id = (select auth.uid())));

DROP POLICY IF EXISTS "rr_earner_select" ON public.referral_rewards;
CREATE POLICY "rr_earner_select" ON public.referral_rewards
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((earner_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "users_insert_own_referrals" ON public.referrals;
CREATE POLICY "users_insert_own_referrals" ON public.referrals
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((referrer_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_referrals" ON public.referrals;
CREATE POLICY "users_read_own_referrals" ON public.referrals
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((referrer_id = (select auth.uid())) OR (referred_id = (select auth.uid()))));

DROP POLICY IF EXISTS "reviews_self_write" ON public.reviews;
CREATE POLICY "reviews_self_write" ON public.reviews
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "saved_cards_delete" ON public.saved_cards;
CREATE POLICY "saved_cards_delete" ON public.saved_cards
  AS PERMISSIVE
  FOR DELETE
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "saved_cards_insert" ON public.saved_cards;
CREATE POLICY "saved_cards_insert" ON public.saved_cards
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "saved_cards_select" ON public.saved_cards;
CREATE POLICY "saved_cards_select" ON public.saved_cards
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "saved_cards_update" ON public.saved_cards;
CREATE POLICY "saved_cards_update" ON public.saved_cards
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING (((select auth.uid()) = user_id))
  WITH CHECK (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "sdc_select_own" ON public.signup_delivery_cashback_awards;
CREATE POLICY "sdc_select_own" ON public.signup_delivery_cashback_awards
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "service_role_write_connected_accounts" ON public.stripe_connected_accounts;
CREATE POLICY "service_role_write_connected_accounts" ON public.stripe_connected_accounts
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_connected_account" ON public.stripe_connected_accounts;
CREATE POLICY "users_read_own_connected_account" ON public.stripe_connected_accounts
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = user_id) OR is_admin()));

DROP POLICY IF EXISTS "service_role_write_stripe_payout_requests" ON public.stripe_payout_requests;
CREATE POLICY "service_role_write_stripe_payout_requests" ON public.stripe_payout_requests
  AS PERMISSIVE
  FOR ALL
  TO public
  USING (((select auth.role()) = 'service_role'::text))
  WITH CHECK (((select auth.role()) = 'service_role'::text));

DROP POLICY IF EXISTS "users_read_own_stripe_payout_requests" ON public.stripe_payout_requests;
CREATE POLICY "users_read_own_stripe_payout_requests" ON public.stripe_payout_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((((select auth.uid()) = user_id) OR is_admin()));

DROP POLICY IF EXISTS "student_verifications_read" ON public.student_verifications;
CREATE POLICY "student_verifications_read" ON public.student_verifications
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR current_user_is_admin() OR (EXISTS ( SELECT 1
   FROM parent_student_links l
  WHERE ((l.student_id = student_verifications.user_id) AND (l.parent_id = (select auth.uid())) AND (l.status = 'active'::text))))));

DROP POLICY IF EXISTS "support_requests_insert_own" ON public.support_requests;
CREATE POLICY "support_requests_insert_own" ON public.support_requests
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((((select auth.uid()) IS NULL) OR (user_id = (select auth.uid()))));

DROP POLICY IF EXISTS "support_requests_select_own" ON public.support_requests;
CREATE POLICY "support_requests_select_own" ON public.support_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_addresses_delete_own" ON public.user_addresses;
CREATE POLICY "customer_addresses_delete_own" ON public.user_addresses
  AS PERMISSIVE
  FOR DELETE
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_addresses_insert_own" ON public.user_addresses;
CREATE POLICY "customer_addresses_insert_own" ON public.user_addresses
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_addresses_select_own" ON public.user_addresses;
CREATE POLICY "customer_addresses_select_own" ON public.user_addresses
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "customer_addresses_update_own" ON public.user_addresses;
CREATE POLICY "customer_addresses_update_own" ON public.user_addresses
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_own_addresses" ON public.user_addresses;
CREATE POLICY "users_own_addresses" ON public.user_addresses
  AS PERMISSIVE
  FOR ALL
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_own_coupons" ON public.user_coupons;
CREATE POLICY "users_own_coupons" ON public.user_coupons
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "deletion_requests_insert_public" ON public.user_deletion_requests;
CREATE POLICY "deletion_requests_insert_public" ON public.user_deletion_requests
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "deletion_requests_select_own" ON public.user_deletion_requests;
CREATE POLICY "deletion_requests_select_own" ON public.user_deletion_requests
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_own_events" ON public.user_events;
CREATE POLICY "users_own_events" ON public.user_events
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_own_profile" ON public.user_intelligence_profiles;
CREATE POLICY "users_own_profile" ON public.user_intelligence_profiles
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "user_read_own_metrics" ON public.user_metrics;
CREATE POLICY "user_read_own_metrics" ON public.user_metrics
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = user_id));

DROP POLICY IF EXISTS "users_manage_own_preferences" ON public.user_preferences;
CREATE POLICY "users_manage_own_preferences" ON public.user_preferences
  AS PERMISSIVE
  FOR ALL
  TO authenticated
  USING ((user_id = (select auth.uid())))
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "user_mark_used" ON public.user_promotions;
CREATE POLICY "user_mark_used" ON public.user_promotions
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "user_read_own_promos" ON public.user_promotions;
CREATE POLICY "user_read_own_promos" ON public.user_promotions
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "subscriptions_insert" ON public.user_subscriptions;
CREATE POLICY "subscriptions_insert" ON public.user_subscriptions
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "subscriptions_select" ON public.user_subscriptions;
CREATE POLICY "subscriptions_select" ON public.user_subscriptions
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "subscriptions_update" ON public.user_subscriptions;
CREATE POLICY "subscriptions_update" ON public.user_subscriptions
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users can insert own profile" ON public.users;
CREATE POLICY "users can insert own profile" ON public.users
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users can read own profile" ON public.users;
CREATE POLICY "users can read own profile" ON public.users
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users insert own" ON public.users;
CREATE POLICY "users insert own" ON public.users
  AS PERMISSIVE
  FOR INSERT
  TO public
  WITH CHECK (((select auth.uid()) = id));

DROP POLICY IF EXISTS "users read own" ON public.users;
CREATE POLICY "users read own" ON public.users
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING (((select auth.uid()) = id));

DROP POLICY IF EXISTS "users_insert_own_profile" ON public.users;
CREATE POLICY "users_insert_own_profile" ON public.users
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users_select_own_profile" ON public.users;
CREATE POLICY "users_select_own_profile" ON public.users
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users_self_insert" ON public.users;
CREATE POLICY "users_self_insert" ON public.users
  AS PERMISSIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (((select auth.uid()) = id));

DROP POLICY IF EXISTS "users_self_read" ON public.users;
CREATE POLICY "users_self_read" ON public.users
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users_self_select" ON public.users;
CREATE POLICY "users_self_select" ON public.users
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((select auth.uid()) = id));

DROP POLICY IF EXISTS "users_self_update" ON public.users;
CREATE POLICY "users_self_update" ON public.users
  AS PERMISSIVE
  FOR UPDATE
  TO authenticated
  USING (((select auth.uid()) = id));

DROP POLICY IF EXISTS "users_update_own_fcm" ON public.users;
CREATE POLICY "users_update_own_fcm" ON public.users
  AS PERMISSIVE
  FOR UPDATE
  TO public
  USING ((id = (select auth.uid())))
  WITH CHECK ((id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_adjustments" ON public.wallet_adjustments;
CREATE POLICY "users_read_own_adjustments" ON public.wallet_adjustments
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "users_read_own_wallet" ON public.wallets;
CREATE POLICY "users_read_own_wallet" ON public.wallets
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING ((user_id = (select auth.uid())));

DROP POLICY IF EXISTS "welcome_cashback_select_own" ON public.welcome_cashback_awards;
CREATE POLICY "welcome_cashback_select_own" ON public.welcome_cashback_awards
  AS PERMISSIVE
  FOR SELECT
  TO authenticated
  USING (((user_id = (select auth.uid())) OR is_admin()));

DROP POLICY IF EXISTS "whatsapp_outbox_own" ON public.whatsapp_outbox;
CREATE POLICY "whatsapp_outbox_own" ON public.whatsapp_outbox
  AS PERMISSIVE
  FOR SELECT
  TO public
  USING ((user_id = (select auth.uid())));

NOTIFY pgrst, 'reload schema';
COMMIT;
