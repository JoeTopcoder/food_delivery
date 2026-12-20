-- app_config change audit trail. app_config has no "who changed it" column and
-- was once mass-corrupted, so record every value change: old -> new, by whom,
-- when. Flags are read at app start, so the admin UI also reminds that a change
-- needs a force-stop + relaunch to take effect on devices.

CREATE TABLE IF NOT EXISTS public.app_config_audit (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  config_key text NOT NULL,
  old_value  text,
  new_value  text,
  action     text NOT NULL,                         -- insert | update | delete
  changed_by uuid REFERENCES public.users(id),
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_app_config_audit_changed_at
  ON public.app_config_audit (changed_at DESC);

ALTER TABLE public.app_config_audit ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS app_config_audit_admin_select ON public.app_config_audit;
CREATE POLICY app_config_audit_admin_select ON public.app_config_audit
  FOR SELECT TO authenticated USING (is_admin());

-- Trigger: log every value change. changed_by is the JWT caller when present
-- (an admin acting in-app), NULL for service-role / direct SQL (shown as System).
CREATE OR REPLACE FUNCTION public.log_app_config_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO app_config_audit (config_key, old_value, new_value, action, changed_by)
    VALUES (NEW.key, NULL, NEW.value, 'insert', auth.uid());
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.value IS DISTINCT FROM OLD.value THEN
      INSERT INTO app_config_audit (config_key, old_value, new_value, action, changed_by)
      VALUES (NEW.key, OLD.value, NEW.value, 'update', auth.uid());
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO app_config_audit (config_key, old_value, new_value, action, changed_by)
    VALUES (OLD.key, OLD.value, NULL, 'delete', auth.uid());
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_app_config_audit ON public.app_config;
CREATE TRIGGER trg_app_config_audit
  AFTER INSERT OR UPDATE OR DELETE ON public.app_config
  FOR EACH ROW EXECUTE FUNCTION public.log_app_config_change();

-- Recent config changes for the admin UI, newest first, with changer name.
CREATE OR REPLACE FUNCTION public.admin_list_config_audit(p_limit int DEFAULT 150)
RETURNS TABLE (
  id          bigint,
  config_key  text,
  old_value   text,
  new_value   text,
  action      text,
  changed_by  uuid,
  changed_by_name text,
  changed_at  timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  RETURN QUERY
    SELECT a.id, a.config_key, a.old_value, a.new_value, a.action,
           a.changed_by,
           COALESCE(NULLIF(trim(u.name), ''), u.email, 'System') AS changed_by_name,
           a.changed_at
    FROM app_config_audit a
    LEFT JOIN users u ON u.id = a.changed_by
    ORDER BY a.changed_at DESC
    LIMIT p_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_config_audit(int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_config_audit(int) TO authenticated;

NOTIFY pgrst, 'reload schema';
