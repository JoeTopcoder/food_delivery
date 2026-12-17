-- Driver contract: one shared template (personalised per driver at render time)
-- that each driver reads and signs with a drawn signature. Admin can read the
-- contract and view the driver's signature.

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Contract template lives in app_config (admin-editable, single source).
--    Placeholders are substituted client-side with the driver's own details:
--    {{driver_name}} {{license_number}} {{vehicle_type}} {{plate_number}}
--    {{company}} {{date}}
-- ─────────────────────────────────────────────────────────────────────────────
INSERT INTO public.app_config (key, value, value_type, description)
VALUES (
  'driver_contract_template',
  $$HOTBITE DELIVERY — INDEPENDENT DRIVER AGREEMENT

This Agreement is made between {{company}} ("the Company") and {{driver_name}} ("the Driver").

1. ENGAGEMENT
The Driver agrees to provide delivery services as an independent contractor using the vehicle registered below. The Driver is not an employee of the Company.

2. VEHICLE & LICENCE
   • Vehicle type: {{vehicle_type}}
   • Plate number: {{plate_number}}
   • Driver's licence: {{license_number}}
The Driver confirms the above details are accurate and that the licence and any required insurance are valid and current.

3. CONDUCT
The Driver will deliver all orders promptly, handle goods and cash responsibly, treat customers and partners courteously, and obey all road-traffic laws.

4. PAYMENTS
The Driver is paid per completed delivery in accordance with the Company's current rate card. The Driver is responsible for their own fuel, maintenance and taxes.

5. CASH FLOAT
Where the Driver pays partner establishments on the Company's behalf, the Driver will reconcile such amounts honestly and promptly as required by the Company.

6. TERMINATION
Either party may end this engagement at any time. Outstanding balances will be settled on termination.

7. ACKNOWLEDGEMENT
By signing below, the Driver confirms they have read, understood and agree to this Agreement.

Signed on {{date}}.$$,
  'string',
  'Driver agreement template; {{placeholders}} filled with each driver''s details at render time.'
)
ON CONFLICT (key) DO NOTHING;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Signatures table — one row per signing event (keeps history).
--    Signature image is stored inline as a base64 PNG to avoid storage-bucket
--    RLS pitfalls; signatures are small.
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.driver_contract_signatures (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id       uuid NOT NULL REFERENCES public.drivers(id) ON DELETE CASCADE,
  signed_name     text NOT NULL,
  signature_png   text NOT NULL,            -- base64-encoded PNG (no data: prefix)
  contract_text   text NOT NULL,            -- snapshot of the rendered contract signed
  signed_at       timestamptz NOT NULL DEFAULT now(),
  device          text,
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_driver_contract_sig_driver
  ON public.driver_contract_signatures (driver_id, signed_at DESC);

ALTER TABLE public.driver_contract_signatures ENABLE ROW LEVEL SECURITY;

-- Driver can read & create their OWN signature (ownership via drivers.user_id).
DROP POLICY IF EXISTS dcs_driver_select ON public.driver_contract_signatures;
CREATE POLICY dcs_driver_select ON public.driver_contract_signatures
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.drivers d
      WHERE d.id = driver_contract_signatures.driver_id
        AND d.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS dcs_driver_insert ON public.driver_contract_signatures;
CREATE POLICY dcs_driver_insert ON public.driver_contract_signatures
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.drivers d
      WHERE d.id = driver_contract_signatures.driver_id
        AND d.user_id = auth.uid()
    )
  );

-- Admins can read every signature.
DROP POLICY IF EXISTS dcs_admin_select ON public.driver_contract_signatures;
CREATE POLICY dcs_admin_select ON public.driver_contract_signatures
  FOR SELECT TO authenticated
  USING (public.is_admin());

GRANT SELECT, INSERT ON public.driver_contract_signatures TO authenticated;

NOTIFY pgrst, 'reload schema';
