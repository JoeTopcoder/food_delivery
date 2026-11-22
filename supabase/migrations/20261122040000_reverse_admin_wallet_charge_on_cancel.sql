-- ─────────────────────────────────────────────────────────────────────────
-- Reverse an admin wallet charge when the order is cancelled.
--
-- When an admin changes a non-wallet order to wallet, the customer's wallet is
-- charged the order total (balance first, remainder → debt_balance). If that
-- order is later CANCELLED, the charge must be undone: reduce the debt it
-- created, credit any balance portion back, and reflect it in available balance.
--
-- Admin cancels are a plain `UPDATE orders SET status='cancelled'` (no refund
-- logic), so this is enforced by a trigger that fires on ANY cancel path. The
-- amount charged is recorded on the order (admin_wallet_charge) so the reversal
-- is exact and idempotent (admin_wallet_charge_reversed).
-- ─────────────────────────────────────────────────────────────────────────

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS admin_wallet_charge numeric,
  ADD COLUMN IF NOT EXISTS admin_wallet_charge_reversed boolean NOT NULL DEFAULT false;

-- 1. Record the charge amount on the order when the admin charges the wallet.
CREATE OR REPLACE FUNCTION public.admin_change_payment_method(
  p_order_id uuid, p_method text, p_admin_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_admin   uuid;
  v_m       text;
  v_old     text;
  v_user    uuid;
  v_total   numeric;
  v_receipt text;
  v_charged boolean := false;
BEGIN
  v_admin := public.require_admin(p_admin_id);
  v_m := lower(trim(p_method));
  IF v_m NOT IN ('cash','card','stripe','wallet') THEN
    RAISE EXCEPTION 'Invalid payment method %', p_method;
  END IF;

  SELECT lower(payment_method), user_id, total_amount, receipt_number
    INTO v_old, v_user, v_total, v_receipt
  FROM orders WHERE id = p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;

  IF v_m = 'wallet' AND COALESCE(v_old,'') <> 'wallet' AND COALESCE(v_total,0) > 0 THEN
    PERFORM public.admin_wallet_adjust(
      v_user, -v_total,
      'Order ' || COALESCE(v_receipt, p_order_id::text) || ' charged to wallet (admin)',
      p_admin_id);
    v_charged := true;
  END IF;

  IF v_m IN ('card','stripe','wallet') THEN
    UPDATE orders SET
      payment_method = v_m,
      payment_status = 'completed',
      -- Record the wallet charge so a later cancel can reverse it exactly.
      admin_wallet_charge          = CASE WHEN v_charged THEN v_total ELSE admin_wallet_charge END,
      admin_wallet_charge_reversed = CASE WHEN v_charged THEN false  ELSE admin_wallet_charge_reversed END,
      updated_at = now()
     WHERE id = p_order_id;
  ELSE
    UPDATE orders SET payment_method = v_m, updated_at = now() WHERE id = p_order_id;
  END IF;

  RETURN jsonb_build_object('ok', true, 'payment_method', v_m, 'wallet_charged', v_charged);
END;
$function$;

-- 2. Trigger: reverse the recorded charge when the order is cancelled.
CREATE OR REPLACE FUNCTION public.reverse_admin_wallet_charge_on_cancel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_amt        numeric;
  v_debt       numeric;
  v_debt_clear numeric;
  v_to_balance numeric;
BEGIN
  IF NEW.status = 'cancelled'
     AND COALESCE(OLD.status,'') <> 'cancelled'
     AND COALESCE(NEW.admin_wallet_charge,0) > 0
     AND NOT COALESCE(NEW.admin_wallet_charge_reversed,false) THEN

    v_amt := NEW.admin_wallet_charge;

    INSERT INTO wallets (user_id) VALUES (NEW.user_id) ON CONFLICT (user_id) DO NOTHING;
    SELECT COALESCE(debt_balance,0) INTO v_debt
      FROM wallets WHERE user_id = NEW.user_id FOR UPDATE;

    -- Undo the debt the charge created first, then credit any balance portion.
    v_debt_clear := LEAST(v_amt, v_debt);
    v_to_balance := v_amt - v_debt_clear;

    UPDATE wallets
       SET debt_balance = GREATEST(0, COALESCE(debt_balance,0) - v_debt_clear),
           balance      = COALESCE(balance,0) + v_to_balance,
           updated_at   = now()
     WHERE user_id = NEW.user_id;

    INSERT INTO wallet_transactions (
      user_id, amount, type, payment_method, status, order_id, description)
    VALUES (
      NEW.user_id, v_amt, 'refund', 'wallet', 'completed', NEW.id,
      'Reversed wallet charge for cancelled order ' ||
        COALESCE(NEW.receipt_number, UPPER(LEFT(NEW.id::text,8))));

    NEW.admin_wallet_charge_reversed := true;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_reverse_admin_wallet_charge ON public.orders;
CREATE TRIGGER trg_reverse_admin_wallet_charge
  BEFORE UPDATE OF status ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.reverse_admin_wallet_charge_on_cancel();

-- 3. Customer self-cancel (cancel_order_with_penalty) refunds wallet orders to
--    BALANCE generically. For an admin-charged order the trigger above already
--    reverses it debt-aware, so skip the generic refund to avoid double-paying.
CREATE OR REPLACE FUNCTION public.cancel_order_with_penalty(
  p_order_id uuid, p_user_id uuid, p_refund_method text DEFAULT 'original'::text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_order orders;
  v_minutes_passed DOUBLE PRECISION;
  v_penalty DECIMAL := 0;
  v_refund DECIMAL := 0;
  v_result TEXT;
  v_refund_method TEXT := COALESCE(NULLIF(p_refund_method, ''), 'original');
BEGIN
  p_user_id := public.pin_to_caller(p_user_id);

  SELECT * INTO v_order FROM orders WHERE id = p_order_id AND user_id = p_user_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;

  IF v_order.status NOT IN ('draft', 'pending', 'confirmed', 'accepted', 'preparing') THEN
    RAISE EXCEPTION 'Cannot cancel order in status: %', v_order.status;
  END IF;

  IF v_refund_method NOT IN ('original', 'wallet') THEN v_refund_method := 'original'; END IF;

  v_minutes_passed := EXTRACT(EPOCH FROM (now() - v_order.ordered_at)) / 60.0;

  IF v_minutes_passed < 5 THEN
    v_result := 'cancelled_free'; v_penalty := 0;
  ELSIF v_order.status = 'preparing' THEN
    v_penalty := ROUND((v_order.total_amount * 0.15)::numeric, 2); v_result := 'cancelled_with_fee';
  ELSE
    v_penalty := 1.00; v_result := 'cancelled_with_fee';
  END IF;

  UPDATE orders SET status = 'cancelled', updated_at = now() WHERE id = p_order_id;

  INSERT INTO wallets (user_id) VALUES (p_user_id) ON CONFLICT (user_id) DO NOTHING;

  -- Admin-charged wallet orders are reversed by trg_reverse_admin_wallet_charge.
  IF v_order.payment_method = 'wallet'
     AND COALESCE(v_order.admin_wallet_charge,0) = 0 THEN
    v_refund := GREATEST((v_order.total_amount - v_penalty)::numeric, 0);
    v_refund_method := 'wallet';

    IF v_refund > 0 THEN
      UPDATE wallets SET balance = balance + v_refund, updated_at = now() WHERE user_id = p_user_id;
      INSERT INTO wallet_transactions (
        user_id, amount, type, payment_method, status, order_id, description)
      VALUES (
        p_user_id, v_refund, 'refund', 'wallet', 'completed', p_order_id,
        CASE WHEN v_penalty > 0
          THEN 'Refund for order #' || UPPER(LEFT(p_order_id::text, 8)) || ' (minus $' || v_penalty::text || ' fee)'
          ELSE 'Full refund for order #' || UPPER(LEFT(p_order_id::text, 8))
        END);
    END IF;

  ELSIF v_order.payment_method = 'card' THEN
    v_refund := GREATEST((v_order.total_amount - v_penalty)::numeric, 0);

    IF v_refund_method = 'wallet' AND v_refund > 0 THEN
      UPDATE wallets SET balance = balance + v_refund, updated_at = now() WHERE user_id = p_user_id;
      INSERT INTO wallet_transactions (
        user_id, amount, type, payment_method, status, order_id, description)
      VALUES (
        p_user_id, v_refund, 'refund', 'wallet', 'completed', p_order_id,
        CASE WHEN v_penalty > 0
          THEN 'Card order refund to wallet for order #' || UPPER(LEFT(p_order_id::text, 8)) || ' (minus $' || v_penalty::text || ' fee)'
          ELSE 'Card order refund to wallet for order #' || UPPER(LEFT(p_order_id::text, 8))
        END);
      UPDATE orders SET payment_status = 'refunded', updated_at = now() WHERE id = p_order_id;
    ELSE
      v_refund_method := 'original';
    END IF;

  ELSIF v_order.payment_method = 'cash' THEN
    v_refund := 0; v_refund_method := 'none';
  ELSE
    v_refund := 0; v_refund_method := 'none';
  END IF;

  IF v_penalty > 0 AND v_order.driver_id IS NOT NULL THEN
    INSERT INTO wallets (user_id, balance) VALUES (v_order.driver_id, v_penalty)
    ON CONFLICT (user_id) DO UPDATE SET balance = wallets.balance + v_penalty, updated_at = now();
    INSERT INTO wallet_transactions (
      user_id, amount, type, payment_method, status, order_id, description)
    VALUES (
      v_order.driver_id, v_penalty, 'tip_received', 'system', 'completed',
      p_order_id, 'Cancellation compensation');
  END IF;

  RETURN jsonb_build_object(
    'result', v_result, 'penalty', v_penalty, 'refund', v_refund,
    'refund_method', v_refund_method, 'payment_method', v_order.payment_method,
    'total_amount', v_order.total_amount, 'minutes_passed', ROUND(v_minutes_passed::numeric, 1));
END;
$function$;

NOTIFY pgrst, 'reload schema';
