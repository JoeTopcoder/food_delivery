-- Admin-editable branding for the customer Cooking Gas section, so the look
-- (brand name, logo, colours, hero text, promo banner carousel) can change
-- WITHOUT shipping a new app build. Single-row table (id = 1).

CREATE TABLE IF NOT EXISTS public.gas_branding (
  id            smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  brand_name    text    NOT NULL DEFAULT 'FESGAS',
  logo_url      text,
  primary_color text    NOT NULL DEFAULT '#0C57A7',   -- FESGAS blue
  accent_color  text    NOT NULL DEFAULT '#E2231A',   -- FESGAS red
  hero_title    text    NOT NULL DEFAULT 'Cooking Gas',
  hero_subtitle text    NOT NULL DEFAULT 'Delivered to your door',
  banners       jsonb   NOT NULL DEFAULT '[]'::jsonb,  -- ["<url>", ...] shown in order
  show_banners  boolean NOT NULL DEFAULT true,
  updated_at    timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.gas_branding ENABLE ROW LEVEL SECURITY;

-- Everyone (incl. anon/guests browsing gas) can read branding.
DROP POLICY IF EXISTS gas_branding_read ON public.gas_branding;
CREATE POLICY gas_branding_read ON public.gas_branding
  FOR SELECT USING (true);

-- Only admins can change it.
DROP POLICY IF EXISTS gas_branding_admin_write ON public.gas_branding;
CREATE POLICY gas_branding_admin_write ON public.gas_branding
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

GRANT SELECT ON public.gas_branding TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.gas_branding TO authenticated;

-- Seed the singleton with FESGAS branding + the uploaded promo creatives.
INSERT INTO public.gas_branding
  (id, brand_name, logo_url, primary_color, accent_color, hero_title, hero_subtitle, banners, show_banners)
VALUES (
  1, 'FESGAS', NULL, '#0C57A7', '#E2231A',
  'Cooking Gas', 'Delivered to your door',
  jsonb_build_array(
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_favourite.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_party.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_gathering.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_homemade.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_dinner.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_seasonings.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_safety.jpg',
    'https://yharweliruemjexmuuxn.supabase.co/storage/v1/object/public/gas-product-images/branding/promo_7krave.jpg'
  ),
  true
)
ON CONFLICT (id) DO NOTHING;

-- Keep updated_at fresh on changes.
CREATE OR REPLACE FUNCTION public.gas_branding_touch()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END; $$;

DROP TRIGGER IF EXISTS trg_gas_branding_touch ON public.gas_branding;
CREATE TRIGGER trg_gas_branding_touch BEFORE UPDATE ON public.gas_branding
  FOR EACH ROW EXECUTE FUNCTION public.gas_branding_touch();

NOTIFY pgrst, 'reload schema';
