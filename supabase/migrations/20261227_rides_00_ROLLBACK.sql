-- ============================================================================
-- HotBite Rides — Phase 1 ROLLBACK. Run ONLY to undo the Phase 1 schema.
-- Drops the new tables and the columns/indexes added to existing tables.
-- Does NOT drop the postgis extension (other code may come to rely on it) and
-- NEVER deletes ride/money/safety data beyond the new tables themselves.
-- Existing ride_requests / ride_driver_requests rows are preserved; only the
-- columns this phase ADDED are removed.
-- ============================================================================

-- New tables (reverse dependency order).
DROP TABLE IF EXISTS public.ride_ratings        CASCADE;
DROP TABLE IF EXISTS public.ride_shares         CASCADE;
DROP TABLE IF EXISTS public.safety_incidents    CASCADE;
DROP TABLE IF EXISTS public.trusted_contacts    CASCADE;
DROP TABLE IF EXISTS public.ride_track_points   CASCADE;
DROP TABLE IF EXISTS public.ride_events         CASCADE;
DROP TABLE IF EXISTS public.ride_change_requests CASCADE;
DROP TABLE IF EXISTS public.ride_codes          CASCADE;
DROP TABLE IF EXISTS public.driver_availability CASCADE;
DROP TABLE IF EXISTS public.driver_shift_checks CASCADE;
DROP TABLE IF EXISTS public.driver_documents    CASCADE;
DROP TABLE IF EXISTS public.vehicles            CASCADE;
DROP TABLE IF EXISTS public.taxi_driver_profiles CASCADE;
DROP TABLE IF EXISTS public.ride_area_flags     CASCADE;
DROP TABLE IF EXISTS public.ride_settings       CASCADE;
DROP TABLE IF EXISTS public.fare_rule_audit     CASCADE;
DROP TABLE IF EXISTS public.fare_rules          CASCADE;

-- Indexes added to existing tables.
DROP INDEX IF EXISTS public.uq_ride_request_key;
DROP INDEX IF EXISTS public.uq_driver_active_ride;
DROP INDEX IF EXISTS public.uq_passenger_active_ride;
DROP INDEX IF EXISTS public.idx_ride_requests_open;
DROP INDEX IF EXISTS public.idx_ride_requests_pickup_geo;
DROP INDEX IF EXISTS public.uq_one_accepted_offer_per_request;
DROP INDEX IF EXISTS public.idx_offers_by_ride;
DROP INDEX IF EXISTS public.idx_offers_by_driver;

-- Columns added to existing tables.
ALTER TABLE public.ride_requests
  DROP COLUMN IF EXISTS offer_cents, DROP COLUMN IF EXISTS official_fare_cents,
  DROP COLUMN IF EXISTS floor_cents, DROP COLUMN IF EXISTS fare_rule_id,
  DROP COLUMN IF EXISTS ride_type, DROP COLUMN IF EXISTS area_id,
  DROP COLUMN IF EXISTS vehicle_class, DROP COLUMN IF EXISTS request_status,
  DROP COLUMN IF EXISTS request_key, DROP COLUMN IF EXISTS expires_at,
  DROP COLUMN IF EXISTS tolls_cents, DROP COLUMN IF EXISTS settled,
  DROP COLUMN IF EXISTS pickup_point, DROP COLUMN IF EXISTS destination_point,
  DROP COLUMN IF EXISTS approx_pickup_point;
ALTER TABLE public.ride_driver_requests
  DROP COLUMN IF EXISTS offer_cents, DROP COLUMN IF EXISTS kind,
  DROP COLUMN IF EXISTS minutes_away, DROP COLUMN IF EXISTS withdrawn_at;

DROP FUNCTION IF EXISTS public.current_driver_id();

-- Phase 5 matching + Phase 6 lifecycle + Phase 7 settlement functions.
DROP FUNCTION IF EXISTS public.rides_driver_eligible(uuid);
DROP FUNCTION IF EXISTS public.create_ride_request(text,double precision,double precision,text,double precision,double precision,numeric,text,text,text,integer,text,timestamptz,text);
DROP FUNCTION IF EXISTS public.submit_ride_offer(uuid,integer,integer,text);
DROP FUNCTION IF EXISTS public.withdraw_ride_offer(uuid);
DROP FUNCTION IF EXISTS public.accept_ride_offer(uuid,uuid,text);
DROP FUNCTION IF EXISTS public.get_ride_code(uuid);
DROP FUNCTION IF EXISTS public.mark_arrived(uuid);
DROP FUNCTION IF EXISTS public.start_ride(uuid,text);
DROP FUNCTION IF EXISTS public.complete_ride(uuid);
DROP FUNCTION IF EXISTS public.mark_no_show(uuid);
DROP FUNCTION IF EXISTS public.cancel_ride(uuid,text);
DROP FUNCTION IF EXISTS public.settle_ride(uuid);

-- Phase 8 admin RPCs.
DROP FUNCTION IF EXISTS public.admin_rides_overview();
DROP FUNCTION IF EXISTS public.admin_set_ride_service_enabled(boolean);
DROP FUNCTION IF EXISTS public.admin_set_ride_area_flag(text,text,boolean,boolean);
DROP FUNCTION IF EXISTS public.admin_approve_fare_rule(uuid);
DROP FUNCTION IF EXISTS public.admin_deactivate_fare_rule(uuid);
DROP FUNCTION IF EXISTS public.admin_review_driver_document(uuid,boolean,text);
DROP FUNCTION IF EXISTS public.admin_set_taxi_approval(uuid,text,text);

-- Driver feed + presence.
DROP FUNCTION IF EXISTS public.rides_go_online(double precision,double precision,text);
DROP FUNCTION IF EXISTS public.rides_go_offline();
DROP FUNCTION IF EXISTS public.rides_open_requests();
DROP FUNCTION IF EXISTS public.rides_my_offers();
DROP FUNCTION IF EXISTS public.rides_driver_current_ride();
DROP FUNCTION IF EXISTS public.rides_request_offers(uuid);
DROP FUNCTION IF EXISTS public.rides_passenger_ride(uuid);

-- Phase 7 columns.
DROP INDEX IF EXISTS public.idx_driver_earnings_ride;
ALTER TABLE public.driver_earnings DROP COLUMN IF EXISTS ride_id;
ALTER TABLE public.ride_requests
  DROP COLUMN IF EXISTS commission_cents, DROP COLUMN IF EXISTS driver_earnings_cents,
  DROP COLUMN IF EXISTS settled_at;

NOTIFY pgrst, 'reload schema';
