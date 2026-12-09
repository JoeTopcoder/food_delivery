-- AI Menu Photo Finder
-- ---------------------------------------------------------------------------
-- Backs the `menu-image-finder` edge function + admin "AI Menu Photos" screen.
-- For every menu item (table is confusingly named `menus`) that has no image,
-- the function searches the web (or the restaurant's own website) for a clean
-- food photo, uploads it to the public `menu-images` bucket, and records a
-- PENDING suggestion here for an admin to approve. Approving copies the image
-- URL onto the live menu item. Nothing touches a live item without approval
-- unless the admin explicitly chose auto-apply.
-- ---------------------------------------------------------------------------

create table if not exists public.menu_image_suggestions (
  id            uuid primary key default gen_random_uuid(),
  menu_item_id  uuid not null references public.menus(id) on delete cascade,
  restaurant_id uuid,
  item_name     text,
  source        text not null default 'web_search'
                  check (source in ('web_search', 'generated')),
  source_url    text,          -- original web location the photo came from
  source_domain text,          -- e.g. kfcjamaica.com
  storage_path  text,          -- path inside the menu-images bucket
  image_url     text,          -- public URL of our re-hosted copy
  width         int,
  height        int,
  confidence    numeric,       -- 0..1 heuristic match score
  status        text not null default 'pending'
                  check (status in ('pending', 'approved', 'rejected', 'applied')),
  created_at    timestamptz not null default now(),
  reviewed_at   timestamptz,
  reviewed_by   uuid
);

-- Only one live pending suggestion per item at a time (re-runs replace it).
create unique index if not exists menu_image_suggestions_pending_item
  on public.menu_image_suggestions (menu_item_id)
  where status = 'pending';

create index if not exists menu_image_suggestions_status_idx
  on public.menu_image_suggestions (status, created_at desc);
create index if not exists menu_image_suggestions_restaurant_idx
  on public.menu_image_suggestions (restaurant_id);

alter table public.menu_image_suggestions enable row level security;

-- Admins manage the whole queue; the edge function uses the service role and
-- bypasses RLS. is_admin() is the existing SECURITY DEFINER helper.
drop policy if exists menu_image_suggestions_admin_all on public.menu_image_suggestions;
create policy menu_image_suggestions_admin_all
  on public.menu_image_suggestions
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Public storage bucket for the re-hosted photos (same shape as other asset
-- buckets in this project).
insert into storage.buckets (id, name, public)
values ('menu-images', 'menu-images', true)
on conflict (id) do update set public = true;

-- Anyone can read menu photos (they render in the customer app); only admins
-- (and the service role) write.
drop policy if exists "menu-images public read" on storage.objects;
create policy "menu-images public read"
  on storage.objects for select
  to public
  using (bucket_id = 'menu-images');

drop policy if exists "menu-images admin write" on storage.objects;
create policy "menu-images admin write"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'menu-images' and public.is_admin());

drop policy if exists "menu-images admin update" on storage.objects;
create policy "menu-images admin update"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'menu-images' and public.is_admin());

notify pgrst, 'reload schema';
