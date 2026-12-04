-- ============================================================================
-- Clear ALL HotBite+ member prices and stop auto-assigning them. Previously
-- default_member_price() auto-set a ~10% member price on every food item whose
-- hotbite_plus_price was null, so members always had a special price. Now a null
-- member price means "no member discount" (member pays the regular price); the
-- min-discount validation on OWNER-set prices is kept. Then clear existing ones.
-- ============================================================================
CREATE OR REPLACE FUNCTION public.default_member_price()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE minpct numeric; regular numeric;
BEGIN
  IF COALESCE(NEW.product_type,'food') = 'grocery' THEN
    RETURN NEW;
  END IF;

  -- Only validate an OWNER-set member price; never auto-populate one.
  IF NEW.hotbite_plus_price IS NOT NULL AND COALESCE(NEW.price,0) > 0 THEN
    regular := NEW.price * (1 - COALESCE(NEW.discount,0)/100.0);
    SELECT value::numeric INTO minpct FROM public.app_config
      WHERE key='minimum_member_discount_percentage';
    minpct := COALESCE(minpct, 3.5);
    IF NEW.hotbite_plus_price > regular * (1 - minpct/100.0) + 0.01 THEN
      RAISE EXCEPTION 'HotBite+ member price must be at least %%% below the regular price', minpct
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

-- Clear every existing member price (members now pay the regular price).
UPDATE public.menus SET hotbite_plus_price = NULL, updated_at = now()
WHERE hotbite_plus_price IS NOT NULL;

NOTIFY pgrst, 'reload schema';
