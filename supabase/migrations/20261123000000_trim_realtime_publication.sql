-- ============================================================================
-- Trim the Realtime publication to cut CPU.
--
-- `supabase_realtime` had ~107 tables, but the app only subscribes to realtime
-- on ~34 of them. Realtime decodes the WAL + evaluates RLS for EVERY write to
-- EVERY published table, so the ~73 unused tables were the top CPU consumer
-- (the `wal->>…` query) — pegging the Nano instance near 100%.
--
-- Keep-list = every table the app actually streams (postgres_changes `table:`
-- refs + .from(t).stream across the whole codebase, incl. the rides/laundry/
-- car-services/package modules). Drop the rest from the publication; their data
-- is untouched, they just stop being broadcast over Realtime (nothing listens).
-- ============================================================================
DO $$
DECLARE
  r record;
  v_keep text[] := ARRAY[
    'app_config','calls','car_service_bookings','chat_messages','conversations',
    'delivery_regions','delivery_tasks','driver_locations','drivers',
    'grocery_categories','laundry_bookings','master_orders','meal_plans','menus',
    'notifications','order_items','orders','package_delivery_requests',
    'restaurant_orders','restaurants','ride_driver_requests','ride_locations',
    'ride_messages','ride_requests','saved_cards','stripe_connected_accounts',
    'surge_zones','typing_indicators','user_addresses','user_coupons',
    'user_subscriptions','wallet_transactions','wallets','zones'
  ];
BEGIN
  FOR r IN
    SELECT tablename FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
      AND tablename <> ALL (v_keep)
  LOOP
    EXECUTE format('ALTER PUBLICATION supabase_realtime DROP TABLE public.%I', r.tablename);
  END LOOP;
END $$;
