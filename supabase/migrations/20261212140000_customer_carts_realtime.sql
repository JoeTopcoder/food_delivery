-- Make customer_carts realtime so the admin User Management "In cart" indicator
-- updates live as customers add/empty their carts, instead of only on refresh.
-- Realtime respects RLS, so admins (customer_carts_admin_read = is_admin()) see
-- all carts while customers still see only their own.

-- REPLICA IDENTITY FULL so DELETE/UPDATE events carry the full old row (needed
-- for the client to know which user's cart emptied).
ALTER TABLE public.customer_carts REPLICA IDENTITY FULL;

-- Add to the realtime publication (idempotent — skip if already a member).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'customer_carts'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.customer_carts;
  END IF;
END$$;

NOTIFY pgrst, 'reload schema';
