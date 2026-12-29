-- Prescription availability should follow the pharmacist on duty.
--
-- Before: pharmacies.accepting_orders was a manual toggle only; a pharmacist
-- opening/closing a shift did nothing, so the customer saw "paused — no
-- pharmacist on duty" even while one was on shift. Fix: when a pharmacy has
-- shift enforcement on, a pharmacist starting a shift opens prescription orders
-- and the last one ending pauses them. Enforcement-off pharmacies keep their
-- manual toggle untouched. Also add pharmacies to the realtime publication so
-- the customer app sees the flip live.

CREATE OR REPLACE FUNCTION public.sync_pharmacy_accepting_from_shifts()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_pharmacy uuid; v_enforce boolean; v_has_active boolean;
BEGIN
  v_pharmacy := COALESCE(NEW.pharmacy_id, OLD.pharmacy_id);
  SELECT shift_enforcement_enabled INTO v_enforce FROM pharmacies WHERE id = v_pharmacy;
  IF v_enforce IS NOT TRUE THEN
    RETURN COALESCE(NEW, OLD);
  END IF;
  SELECT EXISTS(
           SELECT 1 FROM pharmacist_shifts s
            WHERE s.pharmacy_id = v_pharmacy
              AND s.ended_at IS NULL
              AND s.expires_at > now()
         ) INTO v_has_active;
  UPDATE pharmacies
     SET accepting_orders = v_has_active, updated_at = now()
   WHERE id = v_pharmacy
     AND accepting_orders IS DISTINCT FROM v_has_active;
  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_pharmacy_accepting ON public.pharmacist_shifts;
CREATE TRIGGER trg_sync_pharmacy_accepting
AFTER INSERT OR UPDATE OF ended_at, expires_at ON public.pharmacist_shifts
FOR EACH ROW EXECUTE FUNCTION public.sync_pharmacy_accepting_from_shifts();

-- Backfill current state for every enforcement-on pharmacy.
UPDATE pharmacies p
   SET accepting_orders = EXISTS(
         SELECT 1 FROM pharmacist_shifts s
          WHERE s.pharmacy_id = p.id AND s.ended_at IS NULL AND s.expires_at > now()),
       updated_at = now()
 WHERE p.shift_enforcement_enabled;

-- Realtime so the customer landing refreshes the moment it changes.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
     WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'pharmacies'
  ) THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.pharmacies';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
