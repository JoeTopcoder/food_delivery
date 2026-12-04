-- ============================================================================
-- Once an order is cancelled it must STAY cancelled. Previously a cancelled
-- order could still be moved forward (accepted/preparing/…) by the restaurant
-- or admin, effectively un-cancelling it. Lock the terminal 'cancelled' status
-- at the DB so no path (UI, RPC, direct update) can process it again.
-- Other column updates on a cancelled order (e.g. refund fields) still work;
-- only a status change AWAY from 'cancelled' is blocked.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.lock_cancelled_order_status()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.status = 'cancelled' AND NEW.status IS DISTINCT FROM OLD.status THEN
    RAISE EXCEPTION 'This order was cancelled and can no longer be processed'
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END;
$$;

-- Attach to every order table that has a status column.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['orders','restaurant_orders','master_orders'] LOOP
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name=t AND column_name='status') THEN
      EXECUTE format('DROP TRIGGER IF EXISTS lock_cancelled_status ON public.%I', t);
      EXECUTE format(
        'CREATE TRIGGER lock_cancelled_status BEFORE UPDATE ON public.%I
         FOR EACH ROW EXECUTE FUNCTION public.lock_cancelled_order_status()', t);
    END IF;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
