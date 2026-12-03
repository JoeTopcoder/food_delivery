-- ============================================================================
-- Cleanup: drop 4 stale one-off backup tables from 2026-11-06 migrations.
-- (Clears Supabase advisor 0008_rls_enabled_no_policy for these tables.)
--
-- Safety verified before writing:
--   * pg_depend: 0 dependent objects on any of the four.
--   * Repo grep: referenced ONLY by the already-applied historical migrations
--     that created them (20261106000000, 20261106010000) and the one that put
--     RLS on them (20261126120000). No edge function or Flutter code uses them.
--   * They are dated safety copies taken during the grocery-category rename and
--     the 7krave/Island Grill menu import, both long since confirmed good.
--
-- IRREVERSIBLE: this deletes the backup rows. Explicitly authorized by the user
-- for exactly these four tables. The real/live tables (weather_cache,
-- security_baseline, security_secdef_baseline) are intentionally NOT touched.
-- ============================================================================

DROP TABLE IF EXISTS public.grocery_category_rename_backup_20261106;
DROP TABLE IF EXISTS public.ig_menu_backup_20261106;
DROP TABLE IF EXISTS public.ig_optchoice_backup_20261106;
DROP TABLE IF EXISTS public.ig_optgroup_backup_20261106;

NOTIFY pgrst, 'reload schema';
