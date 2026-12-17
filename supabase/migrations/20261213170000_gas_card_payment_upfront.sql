-- Enable CARD (Stripe) payment for gas on the UPFRONT checkout flow.
--
-- Background: migration 20261119140000 switched gas to an upfront-payment model
-- (order is created 'pending_supplier' and paid immediately; no separate
-- 'awaiting_payment' step). gas_pay_wallet was rewritten for that, but
-- gas_confirm_payment (used by the gas-pay-order edge function for Stripe) was
-- NOT — it still hard-required status='awaiting_payment' and forced a jump to
-- 'payment_confirmed'. Result: wallet/cash worked upfront but CARD always failed
-- ("Card payment isn't available yet"), because a freshly placed order is
-- 'pending_supplier'.
--
-- Fix: confirm payment on any unpaid, NON-terminal order and do NOT change the
-- fulfilment status (exactly like the upfront gas_pay_wallet). Still idempotent.

CREATE OR REPLACE FUNCTION public.gas_confirm_payment(
  p_order uuid, p_method text, p_ref text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_status text; v_pay text;
BEGIN
  SELECT status, payment_status INTO v_status, v_pay
    FROM public.gas_orders WHERE id = p_order FOR UPDATE;
  IF v_status IS NULL THEN RAISE EXCEPTION 'order not found' USING ERRCODE = 'P0002'; END IF;
  IF v_pay = 'paid' THEN RETURN; END IF;  -- idempotent

  -- Cannot take payment on a terminal / already-resolved order.
  IF v_status IN ('cancelled','rejected','refunded','refund_pending',
                  'delivered','exchange_completed','completed','failed_delivery') THEN
    RAISE EXCEPTION 'order is % — cannot take payment', v_status USING ERRCODE = 'P0001';
  END IF;

  -- Upfront: mark paid, keep the current fulfilment status unchanged.
  UPDATE public.gas_orders SET
    payment_status = 'paid',
    payment_method = COALESCE(p_method, payment_method),
    payment_ref    = COALESCE(p_ref, payment_ref),
    updated_at     = now()
  WHERE id = p_order;

  INSERT INTO public.gas_order_events (order_id, prev_status, new_status, actor_role, reason)
    VALUES (p_order, v_status, v_status, 'system',
            'payment confirmed upfront: ' || COALESCE(p_method, '?'));
END;
$$;

REVOKE ALL ON FUNCTION public.gas_confirm_payment(uuid, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.gas_confirm_payment(uuid, text, text) TO service_role;

NOTIFY pgrst, 'reload schema';
