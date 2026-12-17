-- Gas order placement notifications.
--
-- Problem: placing a gas order (place_gas_order / direct INSERT into
-- gas_orders) sent NO notification to anyone, and admins never saw new gas
-- orders unless they opened the gas-admin Orders tab while 2FA-elevated.
--
-- Fix: an AFTER INSERT trigger on gas_orders that writes an in-app notification
-- row for every admin and for the supplier owner. The existing
-- trg_notification_push_fcm trigger on public.notifications then delivers the
-- FCM push per recipient automatically, so this gives BOTH the bell row and the
-- push with one insert each. Admins see the bell row via the normal
-- "own notifications" read path (user_id = auth.uid()), so it does NOT depend on
-- aal2/2FA elevation.
--
-- Recursion guard: send_fcm_on_notification_insert() / send-fcm-notification
-- treat a `user_id` key inside notifications.data as "create another row", which
-- would loop forever. This function NEVER puts user_id in data.

CREATE OR REPLACE FUNCTION public.notify_gas_order_placed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _supplier_owner uuid;
  _supplier_name  text;
  _short          text := substr(NEW.id::text, 1, 8);
  _amt            text := to_char((NEW.total_cents / 100.0), 'FM999,999,990');
  _data           jsonb;
BEGIN
  SELECT owner_id, business_name
    INTO _supplier_owner, _supplier_name
    FROM public.gas_suppliers
   WHERE id = NEW.supplier_id;

  -- NOTE: no user_id key here (see recursion guard above).
  _data := jsonb_build_object(
    'gas_order_id', NEW.id::text,
    'supplier_id',  NEW.supplier_id::text
  );

  -- One in-app notification (→ auto push) per admin.
  INSERT INTO public.notifications (user_id, type, title, body, data)
  SELECT u.id,
         'new_gas_order_admin',
         'New Gas Order 🔥',
         'Gas order #' || _short || ' · ' || COALESCE(_supplier_name, 'supplier') || ' · J$' || _amt,
         _data || jsonb_build_object('type', 'new_gas_order_admin')
    FROM public.users u
   WHERE u.role = 'admin';

  -- Notify the supplier owner (if any).
  IF _supplier_owner IS NOT NULL THEN
    INSERT INTO public.notifications (user_id, type, title, body, data)
    VALUES (_supplier_owner,
            'new_gas_order_supplier',
            'New Gas Order 🔥',
            'You have a new gas order #' || _short || ' · J$' || _amt,
            _data || jsonb_build_object('type', 'new_gas_order_supplier'));
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Never block order placement if notification writing fails.
  RAISE WARNING 'notify_gas_order_placed failed for order %: %', NEW.id, SQLERRM;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_gas_order_placed ON public.gas_orders;
CREATE TRIGGER trg_notify_gas_order_placed
  AFTER INSERT ON public.gas_orders
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_gas_order_placed();

NOTIFY pgrst, 'reload schema';
