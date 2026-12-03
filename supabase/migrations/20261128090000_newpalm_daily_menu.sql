-- ============================================================================
-- Per-day menu for New Palm Restaurant (newpalmsrestaurant.com/Menu).
--  (a) Fix enforce_menu_time_window() to use Postgres DOW (Sun=0..Sat=6) to
--      MATCH the app's convention (_WeekdaySelector / MenuItem.availableWeekdays).
--      It previously used ISODOW (Sun=7), which disagreed on Sundays.
--  (b) Set available_weekdays on New Palm's day-specific dishes (DOW: Sun=0,
--      Mon=1 … Sat=6). Everyday items keep empty weekdays (= every day).
-- ============================================================================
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

  IF v_start IS NULL AND v_end IS NULL
     AND (v_days IS NULL OR array_length(v_days,1) IS NULL) THEN
    RETURN NEW;
  END IF;

  v_local := (now() AT TIME ZONE v_tz)::time;
  v_dow   := EXTRACT(DOW FROM (now() AT TIME ZONE v_tz))::int;  -- Sun=0..Sat=6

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

-- New Palm day-specific items (DOW: Sun=0, Mon=1, Tue=2, Wed=3, Thu=4, Fri=5, Sat=6)
DO $$
DECLARE r uuid := '7012c4c7-9111-41b6-af3f-c441251ac363';
BEGIN
  UPDATE menus SET available_weekdays='{1}'         WHERE restaurant_id=r AND is_available AND name='Chicken Soup';
  UPDATE menus SET available_weekdays='{2,4}'       WHERE restaurant_id=r AND is_available AND name='Beef Red Peas Soup';
  UPDATE menus SET available_weekdays='{3}'         WHERE restaurant_id=r AND is_available AND name='Chicken Foot Soup';
  UPDATE menus SET available_weekdays='{5}'         WHERE restaurant_id=r AND is_available AND name='Chicken & Cow Skin Red Peas Soup';
  UPDATE menus SET available_weekdays='{6}'         WHERE restaurant_id=r AND is_available AND name='Soup of the Day';
  UPDATE menus SET available_weekdays='{1,3,4}'     WHERE restaurant_id=r AND is_available AND name='Peanut Porridge';
  UPDATE menus SET available_weekdays='{2}'         WHERE restaurant_id=r AND is_available AND name='Banana Porridge';
  UPDATE menus SET available_weekdays='{5}'         WHERE restaurant_id=r AND is_available AND name='Hominy Porridge';
  UPDATE menus SET available_weekdays='{0,1,2,3,4,6}' WHERE restaurant_id=r AND is_available AND name='Baked Chicken';     -- not Fri
  UPDATE menus SET available_weekdays='{1,2,3,4}'   WHERE restaurant_id=r AND is_available AND name='Stew Pork';
  UPDATE menus SET available_weekdays='{1,3}'       WHERE restaurant_id=r AND is_available AND name='Stew Beef';
  UPDATE menus SET available_weekdays='{2,4}'       WHERE restaurant_id=r AND is_available AND name='Stew Peas with Pigtail';
  UPDATE menus SET available_weekdays='{5}'         WHERE restaurant_id=r AND is_available AND name='Jerk Pork';
  UPDATE menus SET available_weekdays='{5}'         WHERE restaurant_id=r AND is_available AND name='Jerk Chicken';
  UPDATE menus SET available_weekdays='{1,2,3,4,5,6}' WHERE restaurant_id=r AND is_available AND name='Saltfish Fritters'; -- not Sun
END $$;

NOTIFY pgrst, 'reload schema';
