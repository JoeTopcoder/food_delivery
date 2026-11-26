-- Security: ensure every public table has RLS enabled. The only gaps were four
-- leftover backup tables from Nov 6 (no policies, not used by the app). With RLS
-- off they were potentially reachable; enabling RLS with no policy locks them to
-- service-role/admin access only.
ALTER TABLE public.grocery_category_rename_backup_20261106 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ig_menu_backup_20261106     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ig_optchoice_backup_20261106 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ig_optgroup_backup_20261106  ENABLE ROW LEVEL SECURITY;
-- Belt-and-braces: remove any client grants on these backups.
REVOKE ALL ON public.grocery_category_rename_backup_20261106 FROM anon, authenticated;
REVOKE ALL ON public.ig_menu_backup_20261106     FROM anon, authenticated;
REVOKE ALL ON public.ig_optchoice_backup_20261106 FROM anon, authenticated;
REVOKE ALL ON public.ig_optgroup_backup_20261106  FROM anon, authenticated;
