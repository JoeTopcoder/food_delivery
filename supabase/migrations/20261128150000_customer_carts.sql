-- Server-side snapshot of each customer's current cart so admins can see what a
-- customer has in their cart even if they never check out. The cart is otherwise
-- 100% client-side (SharedPreferences); the app upserts this row as the cart
-- changes. One row per user.
CREATE TABLE IF NOT EXISTS public.customer_carts (
  user_id       uuid PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  items         jsonb NOT NULL DEFAULT '[]'::jsonb,
  item_count    int   NOT NULL DEFAULT 0,
  restaurant_id uuid,
  updated_at    timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.customer_carts ENABLE ROW LEVEL SECURITY;

-- Owner manages their own cart row.
DROP POLICY IF EXISTS customer_carts_own ON public.customer_carts;
CREATE POLICY customer_carts_own ON public.customer_carts
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Admins can read every cart.
DROP POLICY IF EXISTS customer_carts_admin_read ON public.customer_carts;
CREATE POLICY customer_carts_admin_read ON public.customer_carts
  FOR SELECT USING (public.is_admin());

NOTIFY pgrst, 'reload schema';
