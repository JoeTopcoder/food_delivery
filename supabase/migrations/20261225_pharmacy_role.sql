-- Add a dedicated 'pharmacy' store role so a pharmacy account logs in straight
-- into the Pharmacy Console (like restaurant/driver/service_provider portals).
ALTER TABLE public.users DROP CONSTRAINT IF EXISTS users_role_check;
ALTER TABLE public.users ADD CONSTRAINT users_role_check
  CHECK (role = ANY (ARRAY['user','customer','driver','restaurant','admin',
                           'service_provider','laundry_provider','host','pharmacy']));

-- Preserve the role for future pharmacy signups created via auth metadata.
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE
  _role TEXT;
  _name TEXT;
BEGIN
  _role := COALESCE(NEW.raw_user_meta_data->>'role', 'customer');
  _name := COALESCE(NEW.raw_user_meta_data->>'name', '');

  IF _role = 'user' THEN
    _role := 'customer';
  END IF;

  IF _role NOT IN ('customer','driver','restaurant','admin','service_provider','pharmacy') THEN
    _role := 'customer';
  END IF;

  BEGIN
    INSERT INTO public.users (id, email, name, role, is_active, created_at, updated_at)
    VALUES (
      NEW.id,
      COALESCE(NEW.email, NEW.id || '@otp.fooddriver.app'),
      _name, _role, TRUE, NOW(), NOW()
    )
    ON CONFLICT (id) DO UPDATE
      SET email = EXCLUDED.email,
          name = CASE WHEN EXCLUDED.name = '' THEN users.name ELSE EXCLUDED.name END,
          role = EXCLUDED.role,
          updated_at = NOW();
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'handle_new_auth_user: users upsert failed: %', SQLERRM;
  END;

  IF _role = 'driver' THEN
    BEGIN
      INSERT INTO public.drivers (user_id, is_available, created_at, updated_at)
      VALUES (NEW.id, FALSE, NOW(), NOW())
      ON CONFLICT (user_id) DO NOTHING;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'handle_new_auth_user: drivers bootstrap failed: %', SQLERRM;
    END;
  END IF;

  RETURN NEW;
END;
$function$;

-- Flip the York Pharmacy login to the store role.
UPDATE public.users SET role = 'pharmacy', updated_at = NOW()
WHERE email = 'pharmacy.york@hotbite.app';

NOTIFY pgrst, 'reload schema';

SELECT email, role FROM public.users WHERE email = 'pharmacy.york@hotbite.app';
