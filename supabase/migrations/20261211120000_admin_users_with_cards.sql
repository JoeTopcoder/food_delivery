-- Admin User Management: show on each user whether they have a card on file.
-- saved_cards RLS is owner-only (auth.uid() = user_id), so admins cannot read
-- other users' cards directly. This SECURITY DEFINER RPC returns, in one call,
-- the set of user_ids that have at least one saved card, and the subset whose
-- card is verified (usable). The admin list screen keys off these sets so each
-- user card can show a "Card" / "Card • unverified" / "No card" chip without a
-- per-user round-trip.

CREATE OR REPLACE FUNCTION public.admin_users_with_cards()
RETURNS jsonb
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE v_result jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Forbidden: admin only' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'any', COALESCE((
      SELECT jsonb_agg(DISTINCT user_id)
      FROM public.saved_cards
    ), '[]'::jsonb),
    'verified', COALESCE((
      SELECT jsonb_agg(DISTINCT user_id)
      FROM public.saved_cards
      WHERE status = 'verified'
    ), '[]'::jsonb)
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_users_with_cards() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_users_with_cards() TO authenticated;

NOTIFY pgrst, 'reload schema';
