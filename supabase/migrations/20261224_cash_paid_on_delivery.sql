-- Cash orders are collected by the driver on delivery, so once an order is marked
-- delivered its payment is effectively complete. Previously cash orders stayed
-- payment_status='pending' forever (every app path left it untouched), so cash
-- revenue looked unpaid. Flip cash orders to 'completed' the moment they become
-- delivered — in a BEFORE UPDATE trigger so it fires regardless of which app
-- (driver / admin / web) sets the status, with no second write.

CREATE OR REPLACE FUNCTION public.mark_cash_paid_on_delivery()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.status = 'delivered'
     AND COALESCE(NEW.payment_method, '') = 'cash'
     AND COALESCE(NEW.payment_status, '') <> 'completed'
  THEN
    NEW.payment_status := 'completed';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_cash_paid_on_delivery ON public.orders;
CREATE TRIGGER trg_cash_paid_on_delivery
  BEFORE UPDATE ON public.orders
  FOR EACH ROW
  WHEN (NEW.status = 'delivered' AND NEW.status IS DISTINCT FROM OLD.status)
  EXECUTE FUNCTION public.mark_cash_paid_on_delivery();

-- Backfill: cash orders already delivered but still marked pending.
UPDATE public.orders
SET payment_status = 'completed'
WHERE status = 'delivered'
  AND payment_method = 'cash'
  AND COALESCE(payment_status, '') <> 'completed';

NOTIFY pgrst, 'reload schema';
