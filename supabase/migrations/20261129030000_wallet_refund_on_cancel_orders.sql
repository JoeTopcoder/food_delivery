-- ============================================================================
-- Wallet refund on single-order cancellation (orders table).
--
-- BUG: a wallet-paid order debits the customer at checkout (place-order ->
-- wallet_deduct). On cancel, the wallet is only credited back when the cancel
-- goes through the cancel_order_with_penalty RPC (the customer self-cancel
-- buttons). When an ADMIN / RESTAURANT / DRIVER cancels -- a raw
-- `UPDATE orders SET status='cancelled'` (admin_orders_screen) or
-- OrderService.updateOrderStatus / cancelOrder (restaurant reject, driver) --
-- nothing refunds the wallet, and there is NO trigger on `orders` to catch it.
-- (master_orders already has trg_master_order_cancelled; orders never did.)
--
-- FIX: a trigger that refunds the wallet on the -> 'cancelled' transition for
-- wallet/completed orders, so EVERY cancel path is covered at the DB level.
--
-- Safety / no double refund:
--   * The customer penalty RPC (cancel_order_with_penalty) already refunds
--     total-minus-penalty itself. It now sets a txn-local GUC
--     'app.skip_wallet_cancel_refund' = <order id> before its own status
--     UPDATE; this trigger sees that and DEFERS, so the RPC path is unchanged.
--   * Admin manual refunds + this trigger coordinate through the `refunds`
--     table: the refund amount is clamped to (total_amount - already-refunded),
--     exactly like admin_refund_order. Re-running on an already-refunded order
--     refunds 0.
--   * admin_wallet_charge > 0 orders (admin charged the order to the wallet as
--     debt) are reversed by trg_reverse_admin_wallet_charge, NOT here -> guarded.
--   * Only fires on the genuine 'completed' wallet payment.
--   * Credits wallets.balance directly (wallets.balance is authoritative) and
--     writes a positive 'refund' wallet_transactions row (ledger credit = +),
--     matching the master_orders trigger and migrations 080/090/112.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.fn_order_cancelled_wallet_refund()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_refunded NUMERIC;
  v_amount   NUMERIC;
BEGIN
  -- Only the transition INTO cancelled.
  IF NEW.status <> 'cancelled' OR OLD.status = 'cancelled' THEN
    RETURN NEW;
  END IF;

  -- The customer penalty RPC owns the refund for this order (it refunds
  -- total-minus-penalty and compensates the driver). Defer to it.
  IF COALESCE(current_setting('app.skip_wallet_cancel_refund', true), '') = NEW.id::text THEN
    RETURN NEW;
  END IF;

  -- Only real, collected wallet payments. Admin wallet CHARGES (debt) are
  -- reversed by trg_reverse_admin_wallet_charge, not refunded here.
  IF NEW.payment_method <> 'wallet'
     OR NEW.payment_status <> 'completed'
     OR COALESCE(NEW.admin_wallet_charge, 0) <> 0
     OR COALESCE(NEW.total_amount, 0) <= 0 THEN
    RETURN NEW;
  END IF;

  -- Over-refund guard shared with admin_refund_order: never pay back more than
  -- (total - already refunded). Idempotent: a fully-refunded order yields 0.
  SELECT COALESCE(SUM(amount), 0) INTO v_refunded
  FROM refunds
  WHERE order_id = NEW.id AND status IN ('approved', 'processed');

  v_amount := ROUND((COALESCE(NEW.total_amount, 0) - v_refunded)::numeric, 2);
  IF v_amount <= 0.001 THEN
    RETURN NEW;
  END IF;

  -- Audit row (also the idempotency ledger that coordinates with admin refunds).
  INSERT INTO refunds (order_id, user_id, amount, reason, status, refund_method,
                       admin_notes, processed_at)
  VALUES (NEW.id, NEW.user_id, v_amount, 'Auto-refund: order cancelled',
          'processed', 'wallet', 'Automatic wallet refund on cancellation', now());

  -- Credit the authoritative balance.
  INSERT INTO wallets (user_id, balance)
    VALUES (NEW.user_id, v_amount)
  ON CONFLICT (user_id) DO UPDATE SET
    balance    = wallets.balance + v_amount,
    updated_at = now();

  -- Ledger credit (positive).
  INSERT INTO wallet_transactions
    (user_id, amount, type, payment_method, status, order_id, description)
  VALUES (
    NEW.user_id, v_amount, 'refund', 'wallet', 'completed', NEW.id,
    'Refund for cancelled order #' || UPPER(LEFT(NEW.id::text, 8))
  );

  -- Reflect the state (does not change status, so this trigger does not recurse;
  -- lock_cancelled_order_status only blocks status changes, not payment_status).
  UPDATE orders SET payment_status = 'refunded', updated_at = now()
  WHERE id = NEW.id AND payment_status IS DISTINCT FROM 'refunded';

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_order_cancelled_wallet_refund ON public.orders;
CREATE TRIGGER trg_order_cancelled_wallet_refund
  AFTER UPDATE OF status ON public.orders
  FOR EACH ROW
  WHEN (NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM 'cancelled')
  EXECUTE FUNCTION public.fn_order_cancelled_wallet_refund();

-- ── Patch the customer penalty RPC to mark its order so the trigger defers ──
-- Body reproduced verbatim from the live definition + one set_config line.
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

  -- This RPC performs its own wallet refund below; tell
  -- trg_order_cancelled_wallet_refund to defer for this order so it is not
  -- refunded twice. Transaction-local (resets at commit/rollback).
  PERFORM set_config('app.skip_wallet_cancel_refund', p_order_id::text, true);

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

COMMIT;
