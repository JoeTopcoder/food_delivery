-- Audit log for Duffel webhook deliveries (flights / stays / cars / payments).
-- The duffel-webhook edge function inserts one row per received event. Admin-only
-- read; writes happen via service role (RLS bypassed), so no INSERT policy needed.

CREATE TABLE IF NOT EXISTS public.duffel_webhook_events (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  duffel_event_id text UNIQUE,            -- Duffel's event id; dedupes retries
  type            text NOT NULL,          -- e.g. order.created, stays.booking.cancelled
  object_id       text,                   -- the order/booking id the event is about
  signature_ok    boolean,                -- did the X-Duffel-Signature verify?
  handled         boolean DEFAULT false,  -- did we match + update a local booking?
  payload         jsonb NOT NULL,
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_duffel_webhook_events_type
  ON public.duffel_webhook_events (type);
CREATE INDEX IF NOT EXISTS idx_duffel_webhook_events_object
  ON public.duffel_webhook_events (object_id);
CREATE INDEX IF NOT EXISTS idx_duffel_webhook_events_created
  ON public.duffel_webhook_events (created_at DESC);

ALTER TABLE public.duffel_webhook_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS duffel_webhook_events_admin_read ON public.duffel_webhook_events;
CREATE POLICY duffel_webhook_events_admin_read
  ON public.duffel_webhook_events
  FOR SELECT TO authenticated
  USING (public.is_admin());

NOTIFY pgrst, 'reload schema';
