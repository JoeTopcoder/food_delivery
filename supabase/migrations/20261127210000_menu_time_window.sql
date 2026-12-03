-- ============================================================================
-- Time-of-day availability for menu items (e.g. New Imperial Court Lunch Box:
-- orderable only 11:00–16:00, Mon–Sat). Generic + reusable for any item.
--   available_start_time / available_end_time  → daily window (restaurant tz)
--   available_weekdays (existing int2[])        → allowed ISO weekdays (1=Mon..7=Sun)
-- A BEFORE INSERT trigger on order_items rejects a time-restricted item ordered
-- outside its window, so it cannot be ordered no matter the client.
-- ============================================================================

ALTER TABLE public.menus ADD COLUMN IF NOT EXISTS available_start_time time;
ALTER TABLE public.menus ADD COLUMN IF NOT EXISTS available_end_time   time;

-- New Imperial Court — Special Lunch Box: 11:00–16:00, Mon–Sat.
UPDATE public.menus
SET available_start_time = '11:00',
    available_end_time   = '16:00',
    available_weekdays   = ARRAY[1,2,3,4,5,6]::smallint[]
WHERE restaurant_id = 'd337bf7d-ec36-45ea-8b63-6760e0b48bac'
  AND category LIKE 'Special Lunch Box%';

CREATE OR REPLACE FUNCTION public.enforce_menu_time_window()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_start time; v_end time; v_days smallint[]; v_name text; v_tz text;
  v_local time; v_dow int;
BEGIN
  IF NEW.menu_item_id IS NULL THEN RETURN NEW; END IF;

  SELECT m.available_start_time, m.available_end_time, m.available_weekdays,
         m.name, COALESCE(r.timezone, 'America/Jamaica')
    INTO v_start, v_end, v_days, v_name, v_tz
  FROM public.menus m
  LEFT JOIN public.restaurants r ON r.id = m.restaurant_id
  WHERE m.id = NEW.menu_item_id;

  -- No restriction on this item.
  IF v_start IS NULL AND v_end IS NULL
     AND (v_days IS NULL OR array_length(v_days,1) IS NULL) THEN
    RETURN NEW;
  END IF;

  v_local := (now() AT TIME ZONE v_tz)::time;
  v_dow   := EXTRACT(ISODOW FROM (now() AT TIME ZONE v_tz))::int;

  IF v_days IS NOT NULL AND array_length(v_days,1) IS NOT NULL
     AND NOT (v_dow = ANY (v_days)) THEN
    RAISE EXCEPTION '% is not available today', v_name
      USING ERRCODE = 'check_violation';
  END IF;

  IF (v_start IS NOT NULL AND v_local <  v_start)
     OR (v_end IS NOT NULL AND v_local >= v_end) THEN
    RAISE EXCEPTION '% is only available between % and %',
      v_name, to_char(v_start,'HH12:MIam'), to_char(v_end,'HH12:MIam')
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS menu_time_window ON public.order_items;
CREATE TRIGGER menu_time_window
  BEFORE INSERT ON public.order_items
  FOR EACH ROW EXECUTE FUNCTION public.enforce_menu_time_window();

NOTIFY pgrst, 'reload schema';
