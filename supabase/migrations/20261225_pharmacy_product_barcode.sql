-- Barcode for OTC products so the pharmacy console can scan-to-find and
-- scan-to-assign. Nullable; unique per pharmacy when set.
ALTER TABLE public.pharmacy_otc_products ADD COLUMN IF NOT EXISTS barcode text;
CREATE UNIQUE INDEX IF NOT EXISTS pharmacy_otc_products_barcode_uq
  ON public.pharmacy_otc_products (pharmacy_id, barcode) WHERE barcode IS NOT NULL;
NOTIFY pgrst, 'reload schema';
