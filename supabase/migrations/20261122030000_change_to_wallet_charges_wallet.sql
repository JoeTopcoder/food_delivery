-- ─────────────────────────────────────────────────────────────────────────
-- When an admin changes an order's payment method TO wallet (from a non-wallet
-- method, e.g. a cash order), actually CHARGE the customer's wallet for the
-- order total. If the balance can't cover it, the shortfall goes to
-- debt_balance so it is carried onto the customer's next order/top-up.
--
-- The charge is routed through the audited admin_wallet_adjust(negative) RPC
-- (balance first, remainder → debt, ledger row written). It only fires when the
-- OLD method was not already wallet, so repeated changes never double-charge
-- (after the first switch the order's method is 'wallet').
-- ─────────────────────────────────────────────────────────────────────────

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

  -- Switching TO wallet from a non-wallet method charges the wallet for the
  -- order. admin_wallet_adjust(negative) deducts what the balance covers and
  -- pushes the rest to debt_balance (carried to the next order), with an
  -- audited ledger row.
  IF v_m = 'wallet' AND COALESCE(v_old,'') <> 'wallet' AND COALESCE(v_total,0) > 0 THEN
    PERFORM public.admin_wallet_adjust(
      v_user,
      -v_total,
      'Order ' || COALESCE(v_receipt, p_order_id::text) || ' charged to wallet (admin)',
      p_admin_id);
    v_charged := true;
  END IF;

  -- Card/wallet methods assert a completed payment; cash stays as-is.
  IF v_m IN ('card','stripe','wallet') THEN
    UPDATE orders SET payment_method = v_m, payment_status = 'completed', updated_at = now()
     WHERE id = p_order_id;
  ELSE
    UPDATE orders SET payment_method = v_m, updated_at = now() WHERE id = p_order_id;
  END IF;

  RETURN jsonb_build_object('ok', true, 'payment_method', v_m, 'wallet_charged', v_charged);
END;
$function$;

NOTIFY pgrst, 'reload schema';
