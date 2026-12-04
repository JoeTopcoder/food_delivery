-- ============================================================================
-- Database linter fix (Supabase advisor 0006_multiple_permissive_policies).
-- LOW-RISK TABLES ONLY: config / catalog / public-read reference tables.
-- NO money, auth, PII, clinical, order/payout/wallet/driver-doc tables touched.
--
-- Each flagged table had a FOR ALL (admin/owner/service) policy PLUS a FOR SELECT
-- read policy; the advisor flags SELECT because FOR ALL also covers SELECT.
-- Fix = replace FOR ALL with explicit INSERT/UPDATE/DELETE policies (replicating
-- Postgres' own ALL write semantics) and fold its read-branch into ONE SELECT
-- policy via OR. Exact-duplicate policies are dropped.
--
-- PROVEN EQUIVALENT before writing (scratchpad verify.py, 49 tables, 0 diffs):
--   * authenticated effective predicates per (action) BYTE-IDENTICAL after true-absorption;
--   * anon effective predicates identical (only admin/owner predicates that are
--     definitionally false for anon were OR-folded in -> no widening);
--   * service_role / internal-role policies left intact.
-- Then dry-run applied in BEGIN..ROLLBACK and re-introspected vs this expected set.
-- ============================================================================

BEGIN;

-- ===== ad_campaigns =====
DROP POLICY IF EXISTS "ad_campaigns_admin_write" ON public."ad_campaigns";
DROP POLICY IF EXISTS "ad_campaigns_read" ON public."ad_campaigns";
CREATE POLICY "ad_campaigns_insert_merged" ON public."ad_campaigns" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "ad_campaigns_update_merged" ON public."ad_campaigns" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "ad_campaigns_delete_merged" ON public."ad_campaigns" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "ad_campaigns_select_merged" ON public."ad_campaigns" AS PERMISSIVE FOR SELECT TO authenticated
  USING ((can_manage_restaurant(restaurant_id)) OR (is_admin()));

-- ===== ad_daily_metrics =====
DROP POLICY IF EXISTS "ad_metrics_admin_write" ON public."ad_daily_metrics";
DROP POLICY IF EXISTS "ad_metrics_read" ON public."ad_daily_metrics";
CREATE POLICY "ad_daily_metrics_insert_merged" ON public."ad_daily_metrics" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "ad_daily_metrics_update_merged" ON public."ad_daily_metrics" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "ad_daily_metrics_delete_merged" ON public."ad_daily_metrics" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "ad_daily_metrics_select_merged" ON public."ad_daily_metrics" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((is_admin() OR (EXISTS ( SELECT 1 FROM ad_campaigns c WHERE ((c.id = ad_daily_metrics.campaign_id) AND can_manage_restaurant(c.restaurant_id)))))) OR (is_admin()));

-- ===== ad_quote_items =====
DROP POLICY IF EXISTS "ad_quote_items_admin_write" ON public."ad_quote_items";
DROP POLICY IF EXISTS "ad_quote_items_read" ON public."ad_quote_items";
CREATE POLICY "ad_quote_items_insert_merged" ON public."ad_quote_items" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "ad_quote_items_update_merged" ON public."ad_quote_items" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "ad_quote_items_delete_merged" ON public."ad_quote_items" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "ad_quote_items_select_merged" ON public."ad_quote_items" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((is_admin() OR (EXISTS ( SELECT 1 FROM (ad_quotes q JOIN ad_requests r ON ((r.id = q.request_id))) WHERE ((q.id = ad_quote_items.quote_id) AND can_manage_restaurant(r.restaurant_id)))))) OR (is_admin()));

-- ===== ad_quotes =====
DROP POLICY IF EXISTS "ad_quotes_admin_write" ON public."ad_quotes";
DROP POLICY IF EXISTS "ad_quotes_read" ON public."ad_quotes";
CREATE POLICY "ad_quotes_insert_merged" ON public."ad_quotes" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "ad_quotes_update_merged" ON public."ad_quotes" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "ad_quotes_delete_merged" ON public."ad_quotes" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "ad_quotes_select_merged" ON public."ad_quotes" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((is_admin() OR (EXISTS ( SELECT 1 FROM ad_requests r WHERE ((r.id = ad_quotes.request_id) AND can_manage_restaurant(r.restaurant_id)))))) OR (is_admin()));

-- ===== ad_settings =====
DROP POLICY IF EXISTS "ad_settings_admin_write" ON public."ad_settings";
DROP POLICY IF EXISTS "ad_settings_read" ON public."ad_settings";
CREATE POLICY "ad_settings_insert_merged" ON public."ad_settings" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "ad_settings_update_merged" ON public."ad_settings" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "ad_settings_delete_merged" ON public."ad_settings" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "ad_settings_select_merged" ON public."ad_settings" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== airports =====
DROP POLICY IF EXISTS "airports_admin" ON public."airports";
DROP POLICY IF EXISTS "airports_select" ON public."airports";
CREATE POLICY "airports_insert_merged" ON public."airports" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "airports_update_merged" ON public."airports" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "airports_delete_merged" ON public."airports" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "airports_select_merged" ON public."airports" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== app_theme =====
DROP POLICY IF EXISTS "service role can update theme" ON public."app_theme";
DROP POLICY IF EXISTS "anyone can read theme" ON public."app_theme";
CREATE POLICY "app_theme_insert_merged" ON public."app_theme" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "app_theme_update_merged" ON public."app_theme" AS PERMISSIVE FOR UPDATE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text))
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "app_theme_delete_merged" ON public."app_theme" AS PERMISSIVE FOR DELETE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "app_theme_select_merged" ON public."app_theme" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== banks =====
DROP POLICY IF EXISTS "banks_admin_all" ON public."banks";
DROP POLICY IF EXISTS "banks_public_read" ON public."banks";
CREATE POLICY "banks_insert_merged" ON public."banks" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (((( SELECT auth.jwt() AS jwt) ->> 'role'::text) = 'service_role'::text));
CREATE POLICY "banks_update_merged" ON public."banks" AS PERMISSIVE FOR UPDATE TO public
  USING (((( SELECT auth.jwt() AS jwt) ->> 'role'::text) = 'service_role'::text))
  WITH CHECK (((( SELECT auth.jwt() AS jwt) ->> 'role'::text) = 'service_role'::text));
CREATE POLICY "banks_delete_merged" ON public."banks" AS PERMISSIVE FOR DELETE TO public
  USING (((( SELECT auth.jwt() AS jwt) ->> 'role'::text) = 'service_role'::text));
CREATE POLICY "banks_select_merged" ON public."banks" AS PERMISSIVE FOR SELECT TO public
  USING (((is_active = true)) OR (((( SELECT auth.jwt() AS jwt) ->> 'role'::text) = 'service_role'::text)));

-- ===== bible_verses =====
DROP POLICY IF EXISTS "bible_verses_admin" ON public."bible_verses";
DROP POLICY IF EXISTS "bible_verses_read" ON public."bible_verses";
CREATE POLICY "bible_verses_insert_merged" ON public."bible_verses" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "bible_verses_update_merged" ON public."bible_verses" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "bible_verses_delete_merged" ON public."bible_verses" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "bible_verses_select_merged" ON public."bible_verses" AS PERMISSIVE FOR SELECT TO anon, authenticated
  USING (((is_active = true)) OR (is_admin()));

-- ===== delivery_regions =====
DROP POLICY IF EXISTS "delivery_regions_admin" ON public."delivery_regions";
DROP POLICY IF EXISTS "delivery_regions_select" ON public."delivery_regions";
CREATE POLICY "delivery_regions_insert_merged" ON public."delivery_regions" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "delivery_regions_update_merged" ON public."delivery_regions" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "delivery_regions_delete_merged" ON public."delivery_regions" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "delivery_regions_select_merged" ON public."delivery_regions" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== dineout_duration_rules =====
DROP POLICY IF EXISTS "dineout_duration_rules_manage" ON public."dineout_duration_rules";
DROP POLICY IF EXISTS "dineout_duration_rules_read" ON public."dineout_duration_rules";
CREATE POLICY "dineout_duration_rules_insert_merged" ON public."dineout_duration_rules" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_duration_rules_update_merged" ON public."dineout_duration_rules" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_duration_rules_delete_merged" ON public."dineout_duration_rules" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_duration_rules_select_merged" ON public."dineout_duration_rules" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_exceptions =====
DROP POLICY IF EXISTS "dineout_exceptions_manage" ON public."dineout_exceptions";
DROP POLICY IF EXISTS "dineout_exceptions_read" ON public."dineout_exceptions";
CREATE POLICY "dineout_exceptions_insert_merged" ON public."dineout_exceptions" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_exceptions_update_merged" ON public."dineout_exceptions" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_exceptions_delete_merged" ON public."dineout_exceptions" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_exceptions_select_merged" ON public."dineout_exceptions" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_packages =====
DROP POLICY IF EXISTS "dineout_packages_manage" ON public."dineout_packages";
DROP POLICY IF EXISTS "dineout_packages_read" ON public."dineout_packages";
CREATE POLICY "dineout_packages_insert_merged" ON public."dineout_packages" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_packages_update_merged" ON public."dineout_packages" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_packages_delete_merged" ON public."dineout_packages" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_packages_select_merged" ON public."dineout_packages" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_schedules =====
DROP POLICY IF EXISTS "dineout_schedules_manage" ON public."dineout_schedules";
DROP POLICY IF EXISTS "dineout_schedules_read" ON public."dineout_schedules";
CREATE POLICY "dineout_schedules_insert_merged" ON public."dineout_schedules" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_schedules_update_merged" ON public."dineout_schedules" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_schedules_delete_merged" ON public."dineout_schedules" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_schedules_select_merged" ON public."dineout_schedules" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_settings =====
DROP POLICY IF EXISTS "dineout_settings_manage" ON public."dineout_settings";
DROP POLICY IF EXISTS "dineout_settings_read" ON public."dineout_settings";
CREATE POLICY "dineout_settings_insert_merged" ON public."dineout_settings" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_settings_update_merged" ON public."dineout_settings" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_settings_delete_merged" ON public."dineout_settings" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_settings_select_merged" ON public."dineout_settings" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_table_combinations =====
DROP POLICY IF EXISTS "dineout_table_combinations_manage" ON public."dineout_table_combinations";
DROP POLICY IF EXISTS "dineout_table_combinations_read" ON public."dineout_table_combinations";
CREATE POLICY "dineout_table_combinations_insert_merged" ON public."dineout_table_combinations" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_table_combinations_update_merged" ON public."dineout_table_combinations" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_table_combinations_delete_merged" ON public."dineout_table_combinations" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_table_combinations_select_merged" ON public."dineout_table_combinations" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== dineout_tables =====
DROP POLICY IF EXISTS "dineout_tables_manage" ON public."dineout_tables";
DROP POLICY IF EXISTS "dineout_tables_read" ON public."dineout_tables";
CREATE POLICY "dineout_tables_insert_merged" ON public."dineout_tables" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_tables_update_merged" ON public."dineout_tables" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_tables_delete_merged" ON public."dineout_tables" AS PERMISSIVE FOR DELETE TO authenticated
  USING ((current_user_owns_restaurant(restaurant_id) OR is_admin()));
CREATE POLICY "dineout_tables_select_merged" ON public."dineout_tables" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== feature_flags =====
DROP POLICY IF EXISTS "feature_flags_admin" ON public."feature_flags";
DROP POLICY IF EXISTS "feature_flags_select" ON public."feature_flags";
CREATE POLICY "feature_flags_insert_merged" ON public."feature_flags" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "feature_flags_update_merged" ON public."feature_flags" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "feature_flags_delete_merged" ON public."feature_flags" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "feature_flags_select_merged" ON public."feature_flags" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== food_categories =====
DROP POLICY IF EXISTS "Only admins can modify food_categories" ON public."food_categories";
DROP POLICY IF EXISTS "Only admins can modify food_categories" ON public."food_categories";
DROP POLICY IF EXISTS "Anyone can read food_categories" ON public."food_categories";
DROP POLICY IF EXISTS "Anyone can read food_categories" ON public."food_categories";
CREATE POLICY "food_categories_insert_merged" ON public."food_categories" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "food_categories_update_merged" ON public."food_categories" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "food_categories_delete_merged" ON public."food_categories" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "food_categories_select_merged" ON public."food_categories" AS PERMISSIVE FOR SELECT TO public
  USING (((is_active = true)) OR (is_admin()));

-- ===== gas_delivery_zones =====
DROP POLICY IF EXISTS "gas_zones_manage" ON public."gas_delivery_zones";
DROP POLICY IF EXISTS "gas_zones_read" ON public."gas_delivery_zones";
CREATE POLICY "gas_delivery_zones_insert_merged" ON public."gas_delivery_zones" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_delivery_zones_update_merged" ON public."gas_delivery_zones" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_gas_supplier(supplier_id))
  WITH CHECK (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_delivery_zones_delete_merged" ON public."gas_delivery_zones" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_delivery_zones_select_merged" ON public."gas_delivery_zones" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((is_active OR can_manage_gas_supplier(supplier_id))) OR (can_manage_gas_supplier(supplier_id)));

-- ===== gas_products =====
DROP POLICY IF EXISTS "gas_products_manage" ON public."gas_products";
DROP POLICY IF EXISTS "gas_products_public_read" ON public."gas_products";
CREATE POLICY "gas_products_insert_merged" ON public."gas_products" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_products_update_merged" ON public."gas_products" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_gas_supplier(supplier_id))
  WITH CHECK (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_products_delete_merged" ON public."gas_products" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_gas_supplier(supplier_id));
CREATE POLICY "gas_products_select_merged" ON public."gas_products" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((can_manage_gas_supplier(supplier_id) OR (is_active AND (EXISTS ( SELECT 1 FROM gas_suppliers s WHERE ((s.id = gas_products.supplier_id) AND (s.verification_status = 'approved'::text) AND (s.is_active = true))))))) OR (can_manage_gas_supplier(supplier_id)));

-- ===== gas_settings =====
DROP POLICY IF EXISTS "gas_settings_admin_write" ON public."gas_settings";
DROP POLICY IF EXISTS "gas_settings_read" ON public."gas_settings";
CREATE POLICY "gas_settings_insert_merged" ON public."gas_settings" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "gas_settings_update_merged" ON public."gas_settings" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "gas_settings_delete_merged" ON public."gas_settings" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "gas_settings_select_merged" ON public."gas_settings" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== gas_suppliers =====
DROP POLICY IF EXISTS "gas_suppliers_admin_write" ON public."gas_suppliers";
DROP POLICY IF EXISTS "gas_suppliers_public_read" ON public."gas_suppliers";
DROP POLICY IF EXISTS "gas_suppliers_manage" ON public."gas_suppliers";
CREATE POLICY "gas_suppliers_insert_merged" ON public."gas_suppliers" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "gas_suppliers_update_merged" ON public."gas_suppliers" AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((can_manage_gas_supplier(id)) OR (is_admin()))
  WITH CHECK ((can_manage_gas_supplier(id)) OR (is_admin()));
CREATE POLICY "gas_suppliers_delete_merged" ON public."gas_suppliers" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "gas_suppliers_select_merged" ON public."gas_suppliers" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((((verification_status = 'approved'::text) AND (is_active = true)) OR can_manage_gas_supplier(id))) OR (is_admin()));

-- ===== grocery_categories =====
DROP POLICY IF EXISTS "admin_manage_grocery_categories" ON public."grocery_categories";
DROP POLICY IF EXISTS "public_read_grocery_categories" ON public."grocery_categories";
CREATE POLICY "grocery_categories_insert_merged" ON public."grocery_categories" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (current_user_is_admin());
CREATE POLICY "grocery_categories_update_merged" ON public."grocery_categories" AS PERMISSIVE FOR UPDATE TO public
  USING (current_user_is_admin())
  WITH CHECK (current_user_is_admin());
CREATE POLICY "grocery_categories_delete_merged" ON public."grocery_categories" AS PERMISSIVE FOR DELETE TO public
  USING (current_user_is_admin());
CREATE POLICY "grocery_categories_select_merged" ON public."grocery_categories" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== hotbite_picks =====
DROP POLICY IF EXISTS "hotbite_picks_admin_all" ON public."hotbite_picks";
DROP POLICY IF EXISTS "hotbite_picks_public_read" ON public."hotbite_picks";
CREATE POLICY "hotbite_picks_insert_merged" ON public."hotbite_picks" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "hotbite_picks_update_merged" ON public."hotbite_picks" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "hotbite_picks_delete_merged" ON public."hotbite_picks" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "hotbite_picks_select_merged" ON public."hotbite_picks" AS PERMISSIVE FOR SELECT TO public
  USING ((((is_active = true) AND ((starts_at IS NULL) OR (starts_at <= now())) AND ((ends_at IS NULL) OR (ends_at >= now())))) OR (is_admin()));

-- ===== laundry_commission_settings =====
DROP POLICY IF EXISTS "laundry_comm_write" ON public."laundry_commission_settings";
DROP POLICY IF EXISTS "laundry_comm_read" ON public."laundry_commission_settings";
CREATE POLICY "laundry_commission_settings_insert_merged" ON public."laundry_commission_settings" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "laundry_commission_settings_update_merged" ON public."laundry_commission_settings" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "laundry_commission_settings_delete_merged" ON public."laundry_commission_settings" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "laundry_commission_settings_select_merged" ON public."laundry_commission_settings" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== laundry_pricing =====
DROP POLICY IF EXISTS "laundry_pricing_write" ON public."laundry_pricing";
DROP POLICY IF EXISTS "lprice_write" ON public."laundry_pricing";
DROP POLICY IF EXISTS "laundry_pricing_select" ON public."laundry_pricing";
DROP POLICY IF EXISTS "lprice_select" ON public."laundry_pricing";
CREATE POLICY "laundry_pricing_insert_merged" ON public."laundry_pricing" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (((EXISTS ( SELECT 1 FROM laundry_providers WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = ( SELECT auth.uid() AS uid))))) OR is_admin()));
CREATE POLICY "laundry_pricing_update_merged" ON public."laundry_pricing" AS PERMISSIVE FOR UPDATE TO public
  USING (((EXISTS ( SELECT 1 FROM laundry_providers WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = ( SELECT auth.uid() AS uid))))) OR is_admin()))
  WITH CHECK (((EXISTS ( SELECT 1 FROM laundry_providers WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = ( SELECT auth.uid() AS uid))))) OR is_admin()));
CREATE POLICY "laundry_pricing_delete_merged" ON public."laundry_pricing" AS PERMISSIVE FOR DELETE TO public
  USING (((EXISTS ( SELECT 1 FROM laundry_providers WHERE ((laundry_providers.id = laundry_pricing.provider_id) AND (laundry_providers.user_id = ( SELECT auth.uid() AS uid))))) OR is_admin()));
CREATE POLICY "laundry_pricing_select_merged" ON public."laundry_pricing" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== laundry_services =====
DROP POLICY IF EXISTS "laundry_services_admin_all" ON public."laundry_services";
DROP POLICY IF EXISTS "ls_admin_write" ON public."laundry_services";
DROP POLICY IF EXISTS "laundry_services_select_all" ON public."laundry_services";
DROP POLICY IF EXISTS "ls_read_all" ON public."laundry_services";
CREATE POLICY "laundry_services_insert_merged" ON public."laundry_services" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "laundry_services_update_merged" ON public."laundry_services" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "laundry_services_delete_merged" ON public."laundry_services" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "laundry_services_select_merged" ON public."laundry_services" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== meal_plans =====
DROP POLICY IF EXISTS "meal_plans_admin" ON public."meal_plans";
DROP POLICY IF EXISTS "meal_plans_select" ON public."meal_plans";
CREATE POLICY "meal_plans_insert_merged" ON public."meal_plans" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((EXISTS ( SELECT 1 FROM users WHERE ((users.id = ( SELECT auth.uid() AS uid)) AND (users.role = ANY (ARRAY['admin'::text, 'restaurant'::text]))))));
CREATE POLICY "meal_plans_update_merged" ON public."meal_plans" AS PERMISSIVE FOR UPDATE TO public
  USING ((EXISTS ( SELECT 1 FROM users WHERE ((users.id = ( SELECT auth.uid() AS uid)) AND (users.role = ANY (ARRAY['admin'::text, 'restaurant'::text]))))))
  WITH CHECK ((EXISTS ( SELECT 1 FROM users WHERE ((users.id = ( SELECT auth.uid() AS uid)) AND (users.role = ANY (ARRAY['admin'::text, 'restaurant'::text]))))));
CREATE POLICY "meal_plans_delete_merged" ON public."meal_plans" AS PERMISSIVE FOR DELETE TO public
  USING ((EXISTS ( SELECT 1 FROM users WHERE ((users.id = ( SELECT auth.uid() AS uid)) AND (users.role = ANY (ARRAY['admin'::text, 'restaurant'::text]))))));
CREATE POLICY "meal_plans_select_merged" ON public."meal_plans" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== membership_plans =====
DROP POLICY IF EXISTS "mplans_admin" ON public."membership_plans";
DROP POLICY IF EXISTS "mplans_read" ON public."membership_plans";
CREATE POLICY "membership_plans_insert_merged" ON public."membership_plans" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "membership_plans_update_merged" ON public."membership_plans" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "membership_plans_delete_merged" ON public."membership_plans" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "membership_plans_select_merged" ON public."membership_plans" AS PERMISSIVE FOR SELECT TO public
  USING ((((is_active = true) OR is_admin())) OR (is_admin()));

-- ===== menu_item_sides =====
DROP POLICY IF EXISTS "Restaurant owners can delete sides" ON public."menu_item_sides";
DROP POLICY IF EXISTS "Restaurant owners can insert sides" ON public."menu_item_sides";
DROP POLICY IF EXISTS "admin_select_all_menu_item_sides" ON public."menu_item_sides";
DROP POLICY IF EXISTS "Anyone can view menu item sides" ON public."menu_item_sides";
DROP POLICY IF EXISTS "Restaurant owners can update sides" ON public."menu_item_sides";
CREATE POLICY "menu_item_sides_insert_merged" ON public."menu_item_sides" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((EXISTS ( SELECT 1 FROM (menus m JOIN restaurants r ON ((r.id = m.restaurant_id))) WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_item_sides_update_merged" ON public."menu_item_sides" AS PERMISSIVE FOR UPDATE TO public
  USING ((EXISTS ( SELECT 1 FROM (menus m JOIN restaurants r ON ((r.id = m.restaurant_id))) WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))))
  WITH CHECK ((EXISTS ( SELECT 1 FROM (menus m JOIN restaurants r ON ((r.id = m.restaurant_id))) WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_item_sides_delete_merged" ON public."menu_item_sides" AS PERMISSIVE FOR DELETE TO public
  USING ((EXISTS ( SELECT 1 FROM (menus m JOIN restaurants r ON ((r.id = m.restaurant_id))) WHERE ((m.id = menu_item_sides.menu_item_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_item_sides_select_merged" ON public."menu_item_sides" AS PERMISSIVE FOR SELECT TO authenticated, public
  USING (true);

-- ===== menu_items =====
DROP POLICY IF EXISTS "menu_items_owner_write" ON public."menu_items";
DROP POLICY IF EXISTS "menu_items_owner_read_write" ON public."menu_items";
DROP POLICY IF EXISTS "menu_items_public_read" ON public."menu_items";
CREATE POLICY "menu_items_insert_merged" ON public."menu_items" AS PERMISSIVE FOR INSERT TO authenticated, public
  WITH CHECK ((EXISTS ( SELECT 1 FROM restaurants r WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_items_update_merged" ON public."menu_items" AS PERMISSIVE FOR UPDATE TO authenticated, public
  USING ((EXISTS ( SELECT 1 FROM restaurants r WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))))
  WITH CHECK ((EXISTS ( SELECT 1 FROM restaurants r WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_items_delete_merged" ON public."menu_items" AS PERMISSIVE FOR DELETE TO authenticated, public
  USING ((EXISTS ( SELECT 1 FROM restaurants r WHERE ((r.id = menu_items.restaurant_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "menu_items_select_merged" ON public."menu_items" AS PERMISSIVE FOR SELECT TO anon, authenticated, public
  USING (true);

-- ===== menu_option_choices =====
DROP POLICY IF EXISTS "menu_option_choices_service_role_all" ON public."menu_option_choices";
DROP POLICY IF EXISTS "Anyone can read option choices" ON public."menu_option_choices";
DROP POLICY IF EXISTS "menu_option_choices_select_all" ON public."menu_option_choices";
CREATE POLICY "menu_option_choices_service_role_all" ON public."menu_option_choices" AS PERMISSIVE FOR ALL TO service_role
  USING (true);
CREATE POLICY "Anyone can read option choices" ON public."menu_option_choices" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== menu_option_groups =====
DROP POLICY IF EXISTS "menu_option_groups_service_role_all" ON public."menu_option_groups";
DROP POLICY IF EXISTS "Anyone can read option groups" ON public."menu_option_groups";
DROP POLICY IF EXISTS "menu_option_groups_select_all" ON public."menu_option_groups";
CREATE POLICY "menu_option_groups_service_role_all" ON public."menu_option_groups" AS PERMISSIVE FOR ALL TO service_role
  USING (true);
CREATE POLICY "Anyone can read option groups" ON public."menu_option_groups" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== menus =====
DROP POLICY IF EXISTS "owners_delete_menus" ON public."menus";
DROP POLICY IF EXISTS "owners_insert_menus" ON public."menus";
DROP POLICY IF EXISTS "admin_select_all_menus" ON public."menus";
DROP POLICY IF EXISTS "public_read_menus" ON public."menus";
DROP POLICY IF EXISTS "owners_update_menus" ON public."menus";
CREATE POLICY "menus_insert_merged" ON public."menus" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR current_user_is_admin()));
CREATE POLICY "menus_update_merged" ON public."menus" AS PERMISSIVE FOR UPDATE TO public
  USING ((current_user_owns_restaurant(restaurant_id) OR current_user_is_admin()))
  WITH CHECK ((current_user_owns_restaurant(restaurant_id) OR current_user_is_admin()));
CREATE POLICY "menus_delete_merged" ON public."menus" AS PERMISSIVE FOR DELETE TO public
  USING ((current_user_owns_restaurant(restaurant_id) OR current_user_is_admin()));
CREATE POLICY "menus_select_merged" ON public."menus" AS PERMISSIVE FOR SELECT TO authenticated, public
  USING ((is_admin()) OR ((((COALESCE(is_available, true) = true) AND (COALESCE(is_filtered, false) = false)) OR current_user_owns_restaurant(restaurant_id) OR current_user_is_admin())));

-- ===== pharmacy_insurance_providers =====
DROP POLICY IF EXISTS "pharmacy_insurers_admin" ON public."pharmacy_insurance_providers";
DROP POLICY IF EXISTS "pharmacy_insurers_read" ON public."pharmacy_insurance_providers";
CREATE POLICY "pharmacy_insurance_providers_insert_merged" ON public."pharmacy_insurance_providers" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (is_admin());
CREATE POLICY "pharmacy_insurance_providers_update_merged" ON public."pharmacy_insurance_providers" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "pharmacy_insurance_providers_delete_merged" ON public."pharmacy_insurance_providers" AS PERMISSIVE FOR DELETE TO authenticated
  USING (is_admin());
CREATE POLICY "pharmacy_insurance_providers_select_merged" ON public."pharmacy_insurance_providers" AS PERMISSIVE FOR SELECT TO authenticated
  USING (true);

-- ===== pharmacy_locations =====
DROP POLICY IF EXISTS "pharmacy_locations_manage" ON public."pharmacy_locations";
DROP POLICY IF EXISTS "pharmacy_locations_read" ON public."pharmacy_locations";
CREATE POLICY "pharmacy_locations_insert_merged" ON public."pharmacy_locations" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_locations_update_merged" ON public."pharmacy_locations" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id))
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_locations_delete_merged" ON public."pharmacy_locations" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_locations_select_merged" ON public."pharmacy_locations" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((can_manage_pharmacy(pharmacy_id) OR (is_active AND (EXISTS ( SELECT 1 FROM pharmacies p WHERE ((p.id = pharmacy_locations.pharmacy_id) AND (p.verification_status = 'approved'::text) AND p.is_active)))))) OR (can_manage_pharmacy(pharmacy_id)));

-- ===== pharmacy_operating_hours =====
DROP POLICY IF EXISTS "pharmacy_hours_manage" ON public."pharmacy_operating_hours";
DROP POLICY IF EXISTS "pharmacy_hours_read" ON public."pharmacy_operating_hours";
CREATE POLICY "pharmacy_operating_hours_insert_merged" ON public."pharmacy_operating_hours" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_operating_hours_update_merged" ON public."pharmacy_operating_hours" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id))
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_operating_hours_delete_merged" ON public."pharmacy_operating_hours" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_operating_hours_select_merged" ON public."pharmacy_operating_hours" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((can_manage_pharmacy(pharmacy_id) OR (EXISTS ( SELECT 1 FROM pharmacies p WHERE ((p.id = pharmacy_operating_hours.pharmacy_id) AND (p.verification_status = 'approved'::text) AND p.is_active))))) OR (can_manage_pharmacy(pharmacy_id)));

-- ===== pharmacy_otc_products =====
DROP POLICY IF EXISTS "pharmacy_otc_manage" ON public."pharmacy_otc_products";
DROP POLICY IF EXISTS "pharmacy_otc_read" ON public."pharmacy_otc_products";
CREATE POLICY "pharmacy_otc_products_insert_merged" ON public."pharmacy_otc_products" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_otc_products_update_merged" ON public."pharmacy_otc_products" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id))
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_otc_products_delete_merged" ON public."pharmacy_otc_products" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_otc_products_select_merged" ON public."pharmacy_otc_products" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((can_manage_pharmacy(pharmacy_id) OR (is_active AND (EXISTS ( SELECT 1 FROM pharmacies p WHERE ((p.id = pharmacy_otc_products.pharmacy_id) AND (p.verification_status = 'approved'::text) AND p.is_active)))))) OR (can_manage_pharmacy(pharmacy_id)));

-- ===== pharmacy_service_zones =====
DROP POLICY IF EXISTS "pharmacy_zones_manage" ON public."pharmacy_service_zones";
DROP POLICY IF EXISTS "pharmacy_zones_read" ON public."pharmacy_service_zones";
CREATE POLICY "pharmacy_service_zones_insert_merged" ON public."pharmacy_service_zones" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_service_zones_update_merged" ON public."pharmacy_service_zones" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id))
  WITH CHECK (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_service_zones_delete_merged" ON public."pharmacy_service_zones" AS PERMISSIVE FOR DELETE TO authenticated
  USING (can_manage_pharmacy(pharmacy_id));
CREATE POLICY "pharmacy_service_zones_select_merged" ON public."pharmacy_service_zones" AS PERMISSIVE FOR SELECT TO authenticated
  USING (((is_active OR can_manage_pharmacy(pharmacy_id))) OR (can_manage_pharmacy(pharmacy_id)));

-- ===== promotions =====
DROP POLICY IF EXISTS "admin_manage_promotions" ON public."promotions";
DROP POLICY IF EXISTS "read_active_promotions" ON public."promotions";
CREATE POLICY "promotions_insert_merged" ON public."promotions" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "promotions_update_merged" ON public."promotions" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "promotions_delete_merged" ON public."promotions" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "promotions_select_merged" ON public."promotions" AS PERMISSIVE FOR SELECT TO public
  USING (((active = true)) OR (is_admin()));

-- ===== restaurant_ads =====
DROP POLICY IF EXISTS "Admins can manage ads" ON public."restaurant_ads";
DROP POLICY IF EXISTS "Anyone can read active ads" ON public."restaurant_ads";
CREATE POLICY "restaurant_ads_insert_merged" ON public."restaurant_ads" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "restaurant_ads_update_merged" ON public."restaurant_ads" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "restaurant_ads_delete_merged" ON public."restaurant_ads" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "restaurant_ads_select_merged" ON public."restaurant_ads" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== restaurant_prep_stats =====
DROP POLICY IF EXISTS "Service role manages prep stats" ON public."restaurant_prep_stats";
DROP POLICY IF EXISTS "Anyone can read prep stats" ON public."restaurant_prep_stats";
CREATE POLICY "restaurant_prep_stats_insert_merged" ON public."restaurant_prep_stats" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "restaurant_prep_stats_update_merged" ON public."restaurant_prep_stats" AS PERMISSIVE FOR UPDATE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text))
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "restaurant_prep_stats_delete_merged" ON public."restaurant_prep_stats" AS PERMISSIVE FOR DELETE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "restaurant_prep_stats_select_merged" ON public."restaurant_prep_stats" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== reviews =====
DROP POLICY IF EXISTS "reviews_self_write" ON public."reviews";
DROP POLICY IF EXISTS "reviews_public_read" ON public."reviews";
DROP POLICY IF EXISTS "admin_select_all_reviews" ON public."reviews";
CREATE POLICY "reviews_insert_merged" ON public."reviews" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((( SELECT auth.uid() AS uid) = user_id));
CREATE POLICY "reviews_select_merged" ON public."reviews" AS PERMISSIVE FOR SELECT TO anon, authenticated
  USING (true);

-- ===== schools =====
DROP POLICY IF EXISTS "schools_admin_all" ON public."schools";
DROP POLICY IF EXISTS "schools_readable" ON public."schools";
CREATE POLICY "schools_insert_merged" ON public."schools" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (current_user_is_admin());
CREATE POLICY "schools_update_merged" ON public."schools" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (current_user_is_admin())
  WITH CHECK (current_user_is_admin());
CREATE POLICY "schools_delete_merged" ON public."schools" AS PERMISSIVE FOR DELETE TO authenticated
  USING (current_user_is_admin());
CREATE POLICY "schools_select_merged" ON public."schools" AS PERMISSIVE FOR SELECT TO authenticated, public
  USING ((is_active) OR (current_user_is_admin()));

-- ===== shipping_companies =====
DROP POLICY IF EXISTS "pkg_companies_admin_all" ON public."shipping_companies";
DROP POLICY IF EXISTS "pkg_companies_service_role" ON public."shipping_companies";
DROP POLICY IF EXISTS "pkg_companies_select_active" ON public."shipping_companies";
CREATE POLICY "pkg_companies_service_role" ON public."shipping_companies" AS PERMISSIVE FOR ALL TO service_role
  USING (true)
  WITH CHECK (true);
CREATE POLICY "shipping_companies_insert_merged" ON public."shipping_companies" AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (pkg_is_admin());
CREATE POLICY "shipping_companies_update_merged" ON public."shipping_companies" AS PERMISSIVE FOR UPDATE TO authenticated
  USING (pkg_is_admin())
  WITH CHECK (pkg_is_admin());
CREATE POLICY "shipping_companies_delete_merged" ON public."shipping_companies" AS PERMISSIVE FOR DELETE TO authenticated
  USING (pkg_is_admin());
CREATE POLICY "shipping_companies_select_merged" ON public."shipping_companies" AS PERMISSIVE FOR SELECT TO authenticated
  USING ((((active = true) OR pkg_is_admin())) OR (pkg_is_admin()));

-- ===== surge_zones =====
DROP POLICY IF EXISTS "surge_zones_admin" ON public."surge_zones";
DROP POLICY IF EXISTS "surge_zones_select" ON public."surge_zones";
CREATE POLICY "surge_zones_insert_merged" ON public."surge_zones" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "surge_zones_update_merged" ON public."surge_zones" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "surge_zones_delete_merged" ON public."surge_zones" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "surge_zones_select_merged" ON public."surge_zones" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== travel_provider_settings =====
DROP POLICY IF EXISTS "admin_manage_travel_settings" ON public."travel_provider_settings";
DROP POLICY IF EXISTS "all_read_travel_settings" ON public."travel_provider_settings";
CREATE POLICY "travel_provider_settings_insert_merged" ON public."travel_provider_settings" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK (is_admin());
CREATE POLICY "travel_provider_settings_update_merged" ON public."travel_provider_settings" AS PERMISSIVE FOR UPDATE TO public
  USING (is_admin())
  WITH CHECK (is_admin());
CREATE POLICY "travel_provider_settings_delete_merged" ON public."travel_provider_settings" AS PERMISSIVE FOR DELETE TO public
  USING (is_admin());
CREATE POLICY "travel_provider_settings_select_merged" ON public."travel_provider_settings" AS PERMISSIVE FOR SELECT TO public
  USING (true);

-- ===== zones =====
DROP POLICY IF EXISTS "Service role manages zones" ON public."zones";
DROP POLICY IF EXISTS "Anyone can read zones" ON public."zones";
CREATE POLICY "zones_insert_merged" ON public."zones" AS PERMISSIVE FOR INSERT TO public
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "zones_update_merged" ON public."zones" AS PERMISSIVE FOR UPDATE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text))
  WITH CHECK ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "zones_delete_merged" ON public."zones" AS PERMISSIVE FOR DELETE TO public
  USING ((( SELECT auth.role() AS role) = 'service_role'::text));
CREATE POLICY "zones_select_merged" ON public."zones" AS PERMISSIVE FOR SELECT TO public
  USING (true);

NOTIFY pgrst, 'reload schema';

COMMIT;
