-- Track grocery carts alongside food carts so admins can see both, and record
-- when each cart was started so admins can see how long it has been sitting.
--
-- Live already had cart_type + PK (user_id, cart_type) applied by hand; this
-- migration captures that (idempotently) and adds created_at.
--
-- created_at is set on INSERT only — the app's upsert never sends it, so
-- ON CONFLICT DO UPDATE leaves it alone. When a cart is emptied the app deletes
-- the row, so the next cart starts a fresh clock.

ALTER TABLE public.customer_carts
  ADD COLUMN IF NOT EXISTS cart_type text NOT NULL DEFAULT 'food';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'customer_carts_cart_type_check'
      AND conrelid = 'public.customer_carts'::regclass
  ) THEN
    ALTER TABLE public.customer_carts
      ADD CONSTRAINT customer_carts_cart_type_check
      CHECK (cart_type IN ('food', 'grocery'));
  END IF;

  -- Primary key must be (user_id, cart_type): one food + one grocery cart per user.
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid = 'public.customer_carts'::regclass
      AND c.contype = 'p'
      AND pg_get_constraintdef(c.oid) = 'PRIMARY KEY (user_id, cart_type)'
  ) THEN
    ALTER TABLE public.customer_carts DROP CONSTRAINT IF EXISTS customer_carts_pkey;
    ALTER TABLE public.customer_carts
      ADD CONSTRAINT customer_carts_pkey PRIMARY KEY (user_id, cart_type);
  END IF;
END $$;

ALTER TABLE public.customer_carts
  ADD COLUMN IF NOT EXISTS created_at timestamptz;

-- Best available start time for carts that predate this column.
UPDATE public.customer_carts SET created_at = updated_at WHERE created_at IS NULL;

ALTER TABLE public.customer_carts
  ALTER COLUMN created_at SET DEFAULT now(),
  ALTER COLUMN created_at SET NOT NULL;

NOTIFY pgrst, 'reload schema';
