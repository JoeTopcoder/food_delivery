-- ============================================================================
-- Pharmacies as STORES (listing only)
--
-- Surfaces each live pharmacy as a row in `restaurants` with store_type
-- 'pharmacy', so it appears in the unified store catalogue / search / launcher
-- like a grocery store. This is a LISTING MIRROR only — the regulated pharmacy
-- workflow (prescriptions, quotes, OTC orders, pharmacist shifts, payments)
-- stays entirely in the pharmacy_* schema. The storefront row carries no menu /
-- clinical data; tapping it opens the pharmacy module in the app.
--
-- The mirror is kept in sync by an AFTER trigger on `pharmacies`. A pharmacy
-- that is not (approved + active) has its storefront row deactivated, not
-- deleted, so history/links survive.
--
-- NOTE: the live store_type CHECK is ('food','grocery','both','lunch') — the
-- committed 061 migration had only 3 values (drift), so we rebuild from live.
-- ============================================================================

-- 1) Allow the 'pharmacy' store type (rebuilt from the LIVE definition + pharmacy).
ALTER TABLE public.restaurants DROP CONSTRAINT IF EXISTS restaurants_store_type_check;
ALTER TABLE public.restaurants ADD CONSTRAINT restaurants_store_type_check
  CHECK (store_type IN ('food','grocery','both','lunch','pharmacy'));

-- 2) Link a storefront row back to its pharmacy (one row per pharmacy).
ALTER TABLE public.restaurants
  ADD COLUMN IF NOT EXISTS pharmacy_id uuid REFERENCES public.pharmacies(id) ON DELETE CASCADE;
CREATE UNIQUE INDEX IF NOT EXISTS restaurants_pharmacy_id_uq
  ON public.restaurants(pharmacy_id) WHERE pharmacy_id IS NOT NULL;

-- 3) Mirror one pharmacy into its storefront row (insert / refresh / deactivate).
CREATE OR REPLACE FUNCTION public.sync_pharmacy_storefront(p_pharmacy uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  ph   public.pharmacies%ROWTYPE;
  live boolean;
BEGIN
  SELECT * INTO ph FROM public.pharmacies WHERE id = p_pharmacy;
  IF NOT FOUND THEN RETURN; END IF;

  live := (ph.verification_status = 'approved' AND ph.is_active);

  INSERT INTO public.restaurants
    (owner_id, name, store_type, description, address, latitude, longitude,
     image_url, phone, email, is_open, is_active, is_verified, status, pharmacy_id)
  VALUES
    (ph.owner_id, ph.business_name, 'pharmacy', 'Pharmacy', ph.address,
     ph.latitude, ph.longitude, ph.logo_url, ph.contact_phone, ph.contact_email,
     (live AND ph.accepting_orders), live, live,
     CASE WHEN live THEN 'approved' ELSE 'draft' END, ph.id)
  ON CONFLICT (pharmacy_id) WHERE pharmacy_id IS NOT NULL
  DO UPDATE SET
    owner_id    = EXCLUDED.owner_id,
    name        = EXCLUDED.name,
    store_type  = 'pharmacy',
    address     = EXCLUDED.address,
    latitude    = EXCLUDED.latitude,
    longitude   = EXCLUDED.longitude,
    image_url   = EXCLUDED.image_url,
    phone       = EXCLUDED.phone,
    email       = EXCLUDED.email,
    is_open     = EXCLUDED.is_open,
    is_active   = EXCLUDED.is_active,
    is_verified = EXCLUDED.is_verified,
    status      = EXCLUDED.status,
    updated_at  = now();
END;
$$;

-- 4) Keep the mirror in step with the pharmacy record.
CREATE OR REPLACE FUNCTION public.trg_sync_pharmacy_storefront()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.sync_pharmacy_storefront(NEW.id);
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_pharmacy_storefront ON public.pharmacies;
CREATE TRIGGER trg_pharmacy_storefront
  AFTER INSERT OR UPDATE OF business_name, address, latitude, longitude, logo_url,
    contact_phone, contact_email, accepting_orders, verification_status, is_active
  ON public.pharmacies
  FOR EACH ROW EXECUTE FUNCTION public.trg_sync_pharmacy_storefront();

-- 5) Backfill storefront rows for existing pharmacies.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT id FROM public.pharmacies LOOP
    PERFORM public.sync_pharmacy_storefront(r.id);
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
