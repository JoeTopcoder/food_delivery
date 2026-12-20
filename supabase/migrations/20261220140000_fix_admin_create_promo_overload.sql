-- admin_create_promo had TWO overloads: a 6-arg (no target email) and a 7-arg
-- (with p_target_user_email). When the admin app created a promo WITHOUT a
-- target email it omitted that param, leaving PostgREST unable to choose
-- between the two candidates (PGRST203), so every general promo creation failed
-- with a generic "something went wrong". The 7-arg version already handles the
-- no-target case (p_target_user_email DEFAULT NULL), so drop the stale overload.

DROP FUNCTION IF EXISTS public.admin_create_promo(
  text, text, numeric, numeric, integer, timestamptz
);

NOTIFY pgrst, 'reload schema';
