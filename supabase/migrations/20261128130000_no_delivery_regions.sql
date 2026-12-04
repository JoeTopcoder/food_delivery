-- Admin-defined "no-delivery" spots inside the delivery zones. An exclusion
-- region (is_exclusion=true) blacks out delivery for any address inside it, even
-- if that address also falls within a coverage region. active_region_ids_for_point
-- returns empty for such points, so all existing deliverability checks treat them
-- as out-of-area.
ALTER TABLE public.delivery_regions ADD COLUMN IF NOT EXISTS is_exclusion boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.active_region_ids_for_point(p_lat double precision, p_lng double precision)
RETURNS uuid[]
LANGUAGE sql
STABLE
AS $function$
  SELECT CASE
    WHEN EXISTS (
      SELECT 1 FROM public.delivery_regions e
      WHERE e.is_active AND e.is_exclusion
        AND public.point_in_region(p_lat, p_lng, e.id)
    ) THEN ARRAY[]::uuid[]
    ELSE COALESCE((
      SELECT array_agg(dr.id)
      FROM public.delivery_regions dr
      WHERE dr.is_active AND NOT dr.is_exclusion
        AND public.point_in_region(p_lat, p_lng, dr.id)
    ), ARRAY[]::uuid[])
  END;
$function$;

NOTIFY pgrst, 'reload schema';
