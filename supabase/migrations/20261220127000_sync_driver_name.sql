-- Keep a driver's name consistent across the database. The name is stored in
-- two places: users.name (the account, used by orders/wallet/etc.) and the
-- denormalized copy drivers.full_name (used by payout/leaderboard code). When
-- one was edited the other went stale (e.g. users.name='Test Driver' while
-- drivers.full_name='Admin Driver'), so names disagreed depending on the screen.
--
-- Fix: two-way sync triggers. A rename in either column propagates to the other.
-- The "IS DISTINCT FROM" guards stop the triggers from recursing: once the paired
-- column already matches, the mirroring UPDATE is a no-op and fires nothing.
-- (driver_leaderboard is a VIEW, so it reflects these automatically.)

-- users.name changed -> mirror onto drivers.full_name
CREATE OR REPLACE FUNCTION public.sync_driver_name_from_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.name IS DISTINCT FROM OLD.name THEN
    UPDATE drivers
      SET full_name = NEW.name
      WHERE user_id = NEW.id
        AND full_name IS DISTINCT FROM NEW.name;
  END IF;
  RETURN NEW;
END;
$$;

-- drivers.full_name changed -> mirror onto users.name
CREATE OR REPLACE FUNCTION public.sync_user_name_from_driver()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.full_name IS DISTINCT FROM OLD.full_name
     AND NULLIF(trim(NEW.full_name), '') IS NOT NULL
     AND NEW.user_id IS NOT NULL THEN
    UPDATE users
      SET name = NEW.full_name
      WHERE id = NEW.user_id
        AND name IS DISTINCT FROM NEW.full_name;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_driver_name_from_user ON public.users;
CREATE TRIGGER trg_sync_driver_name_from_user
  AFTER UPDATE OF name ON public.users
  FOR EACH ROW EXECUTE FUNCTION public.sync_driver_name_from_user();

DROP TRIGGER IF EXISTS trg_sync_user_name_from_driver ON public.drivers;
CREATE TRIGGER trg_sync_user_name_from_driver
  AFTER UPDATE OF full_name ON public.drivers
  FOR EACH ROW EXECUTE FUNCTION public.sync_user_name_from_driver();

-- One-time backfill: make the stored driver name match the account name
-- (users.name is the source of truth across the app).
UPDATE drivers d
  SET full_name = u.name
  FROM users u
  WHERE d.user_id = u.id
    AND NULLIF(trim(u.name), '') IS NOT NULL
    AND d.full_name IS DISTINCT FROM u.name;

NOTIFY pgrst, 'reload schema';
