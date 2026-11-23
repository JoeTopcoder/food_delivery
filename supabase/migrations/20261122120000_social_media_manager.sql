-- ============================================================================
-- SOCIAL MEDIA MANAGER — an AI marketing "staff" that drafts daily social posts
-- (caption + hashtags + CTA + image brief) for the admin to download & post, or
-- (later) auto-post via a connected social login. Drafts only; admin approves.
-- ============================================================================
BEGIN;

-- Config
INSERT INTO public.app_config (key, value) VALUES
  ('social_media_manager_enabled', 'true')
ON CONFLICT (key) DO NOTHING;

-- Register the AI staff role (shows up in the AI staff roster).
INSERT INTO public.ai_staff_roles
  (slug, title, department, job_description, data_categories,
   daily_reporting_requirements, max_suggestions, model, status, sort_order)
VALUES
  ('social_media_manager', 'Social Media Manager', 'Marketing',
   'Designs daily social media posts for HotBite (food + groceries, Jamaica) — '
   || 'scroll-stopping caption, hashtags, a call-to-action, and an image brief. '
   || 'Features real restaurants/offers only; never invents a discount. Produces '
   || 'drafts the admin downloads and posts (or auto-posts when a social account '
   || 'is connected).',
   ARRAY['restaurants','promotions','orders'],
   'One ready-to-post social draft per day.',
   1, 'gpt-4o-mini', 'active', 100)
ON CONFLICT (slug) DO NOTHING;

-- Posts the AI staff drafts.
CREATE TABLE IF NOT EXISTS public.social_posts (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  for_date      date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Jamaica')::date,
  platform      text NOT NULL DEFAULT 'all'
                  CHECK (platform IN ('all','instagram','facebook','twitter','tiktok')),
  caption       text NOT NULL,
  hashtags      text[] NOT NULL DEFAULT '{}',
  cta           text,
  image_prompt  text,              -- brief for designing/generating the graphic
  image_url     text,              -- filled when an image is generated/uploaded
  restaurant_id uuid REFERENCES public.restaurants(id) ON DELETE SET NULL,
  status        text NOT NULL DEFAULT 'draft'
                  CHECK (status IN ('draft','approved','posted','archived')),
  posted_at     timestamptz,
  created_by    text NOT NULL DEFAULT 'ai',   -- 'ai' or an admin id
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_social_posts_date ON public.social_posts(for_date DESC);
CREATE INDEX IF NOT EXISTS idx_social_posts_status ON public.social_posts(status);

ALTER TABLE public.social_posts ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS social_posts_admin ON public.social_posts;
CREATE POLICY social_posts_admin ON public.social_posts
  FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

COMMIT;

NOTIFY pgrst, 'reload schema';
