-- ============================================================================
-- Super-admin DB health monitor.
--
-- The CPU/RAM/disk gauges in the Supabase dashboard are HOST metrics that
-- Postgres itself cannot report. But the signals that WARN before CPU pegs ARE
-- queryable from the DB: connection saturation, long-running / idle-in-tx
-- queries, cache hit ratio, DB size, and transaction-id wraparound age. This
-- RPC returns those with a derived healthy/warning/critical status per metric
-- plus an overall status, so a super admin sees trouble coming.
--
-- Gated to super admins only (same gate as the accounting export). SECURITY
-- DEFINER because pg_stat_activity / pg_database_size need elevated visibility.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.admin_db_health()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
AS $function$
DECLARE
  v_max_conns      int;
  v_used_conns     int;
  v_active         int;
  v_idle_in_tx     int;
  v_longest_s      numeric;
  v_longest_idle_s numeric;
  v_db_bytes       bigint;
  v_cache_ratio    numeric;
  v_wrap_pct       numeric;
  v_conn_pct       numeric;
  v_now            timestamptz := now();

  -- per-metric status helper results
  v_conn_status  text;
  v_query_status text;
  v_idle_status  text;
  v_cache_status text;
  v_wrap_status  text;
  v_overall      text;
  v_worst        int;
  v_rt_tables    int;
  v_last_order_s numeric;
BEGIN
  IF NOT public.current_user_is_super_admin() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  -- Connections — match the Supabase dashboard's "Database connections" gauge:
  -- only the app-facing client backends (role `authenticator` / app roles),
  -- NOT Supabase's own internal roles (supabase_admin, pgbouncer, the auth/
  -- storage/replication admins) or background workers. Counting all of
  -- pg_stat_activity over-reports (~23 vs the dashboard's ~4).
  SELECT setting::int INTO v_max_conns FROM pg_settings WHERE name = 'max_connections';
  SELECT count(*) INTO v_used_conns
    FROM pg_stat_activity
    WHERE backend_type = 'client backend'
      AND usename NOT IN (
        'supabase_admin','supabase_auth_admin','supabase_storage_admin',
        'supabase_replication_admin','supabase_read_only_user',
        'supabase_functions_admin','pgbouncer','postgres');
  SELECT count(*) INTO v_active
    FROM pg_stat_activity
    WHERE state = 'active'
      AND backend_type = 'client backend'
      AND usename NOT IN (
        'supabase_admin','supabase_auth_admin','supabase_storage_admin',
        'supabase_replication_admin','supabase_read_only_user',
        'supabase_functions_admin','pgbouncer','postgres');
  SELECT count(*) INTO v_idle_in_tx
    FROM pg_stat_activity WHERE state = 'idle in transaction';
  v_conn_pct := ROUND((v_used_conns::numeric / NULLIF(v_max_conns, 0)) * 100, 1);

  -- Longest running active (non-idle) query, excluding this call itself
  SELECT COALESCE(ROUND(MAX(EXTRACT(EPOCH FROM (v_now - query_start)))::numeric, 1), 0)
    INTO v_longest_s
    FROM pg_stat_activity
    WHERE state = 'active'
      AND query_start IS NOT NULL
      AND pid <> pg_backend_pid()
      AND backend_type = 'client backend';

  -- Longest idle-in-transaction (these hold locks + bloat)
  SELECT COALESCE(ROUND(MAX(EXTRACT(EPOCH FROM (v_now - state_change)))::numeric, 1), 0)
    INTO v_longest_idle_s
    FROM pg_stat_activity
    WHERE state = 'idle in transaction' AND state_change IS NOT NULL;

  -- Database size
  SELECT pg_database_size(current_database()) INTO v_db_bytes;

  -- Cache hit ratio (heap blocks served from shared buffers vs disk)
  SELECT ROUND(
           (SUM(blks_hit)::numeric / NULLIF(SUM(blks_hit + blks_read), 0)) * 100, 2)
    INTO v_cache_ratio
    FROM pg_stat_database
    WHERE datname = current_database();

  -- Transaction-id wraparound: how close the oldest DB is to the 2.1bn horizon
  SELECT ROUND(MAX(age(datfrozenxid))::numeric / 2000000000 * 100, 2)
    INTO v_wrap_pct
    FROM pg_database;

  -- Service-check signals
  SELECT count(*) INTO v_rt_tables
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public';

  SELECT COALESCE(ROUND(EXTRACT(EPOCH FROM (v_now - MAX(ordered_at)))::numeric, 0), -1)
    INTO v_last_order_s
    FROM public.orders;

  -- Derive per-metric status
  v_conn_status := CASE
    WHEN v_conn_pct >= 90 THEN 'critical'
    WHEN v_conn_pct >= 75 THEN 'warning' ELSE 'healthy' END;

  v_query_status := CASE
    WHEN v_longest_s >= 120 THEN 'critical'
    WHEN v_longest_s >= 30  THEN 'warning' ELSE 'healthy' END;

  v_idle_status := CASE
    WHEN v_idle_in_tx >= 5 OR v_longest_idle_s >= 120 THEN 'critical'
    WHEN v_idle_in_tx >= 2 OR v_longest_idle_s >= 30  THEN 'warning' ELSE 'healthy' END;

  v_cache_status := CASE
    WHEN v_cache_ratio < 90 THEN 'critical'
    WHEN v_cache_ratio < 98 THEN 'warning' ELSE 'healthy' END;

  v_wrap_status := CASE
    WHEN v_wrap_pct >= 75 THEN 'critical'
    WHEN v_wrap_pct >= 50 THEN 'warning' ELSE 'healthy' END;

  -- Overall = worst of the metric statuses (3=critical, 2=warning, 1=healthy)
  v_worst := GREATEST(
    CASE v_conn_status  WHEN 'critical' THEN 3 WHEN 'warning' THEN 2 ELSE 1 END,
    CASE v_query_status WHEN 'critical' THEN 3 WHEN 'warning' THEN 2 ELSE 1 END,
    CASE v_idle_status  WHEN 'critical' THEN 3 WHEN 'warning' THEN 2 ELSE 1 END,
    CASE v_cache_status WHEN 'critical' THEN 3 WHEN 'warning' THEN 2 ELSE 1 END,
    CASE v_wrap_status  WHEN 'critical' THEN 3 WHEN 'warning' THEN 2 ELSE 1 END);
  v_overall := CASE v_worst WHEN 3 THEN 'critical' WHEN 2 THEN 'warning' ELSE 'healthy' END;

  RETURN jsonb_build_object(
    'generated_at', v_now,
    'overall_status', v_overall,
    'region', 'West US (Oregon) · us-west-2 · Nano',
    'services', jsonb_build_array(
      jsonb_build_object(
        'label','Database availability',
        'status', CASE WHEN v_conn_status = 'critical' THEN 'degraded' ELSE 'operational' END,
        'detail', v_used_conns || '/' || v_max_conns || ' connections'),
      jsonb_build_object(
        'label','Realtime streams',
        'status', CASE WHEN v_rt_tables > 0 THEN 'operational' ELSE 'down' END,
        'detail', v_rt_tables || ' tables published'),
      jsonb_build_object(
        'label','Orders pipeline',
        'status', CASE
          WHEN v_last_order_s < 0 THEN 'unknown'
          WHEN v_last_order_s <= 86400 THEN 'operational' ELSE 'idle' END,
        'detail', CASE
          WHEN v_last_order_s < 0 THEN 'no orders yet'
          WHEN v_last_order_s < 3600 THEN 'last order ' || ROUND(v_last_order_s/60) || ' min ago'
          ELSE 'last order ' || ROUND(v_last_order_s/3600) || ' h ago' END)
    ),
    'metrics', jsonb_build_array(
      jsonb_build_object(
        'key','connections','label','Connections',
        'value', v_used_conns, 'max', v_max_conns, 'pct', v_conn_pct,
        'active', v_active,
        'display', v_used_conns || ' / ' || v_max_conns || ' (' || v_conn_pct || '%)',
        'status', v_conn_status,
        'hint','Pooled + direct backends in use. Near max = new requests get refused.'),
      jsonb_build_object(
        'key','longest_query','label','Longest Query',
        'value', v_longest_s,
        'display', v_longest_s || 's',
        'status', v_query_status,
        'hint','Slowest active client query. A stuck query pegs CPU and blocks others.'),
      jsonb_build_object(
        'key','idle_in_tx','label','Idle in Transaction',
        'value', v_idle_in_tx, 'longest_s', v_longest_idle_s,
        'display', v_idle_in_tx || ' open' ||
          CASE WHEN v_longest_idle_s > 0 THEN ' (' || v_longest_idle_s || 's)' ELSE '' END,
        'status', v_idle_status,
        'hint','Transactions left open hold locks and cause table bloat.'),
      jsonb_build_object(
        'key','cache_hit','label','Cache Hit Ratio',
        'value', COALESCE(v_cache_ratio, 100),
        'display', COALESCE(v_cache_ratio, 100) || '%',
        'status', v_cache_status,
        'hint','Reads served from RAM vs disk. Low = RAM too small for the working set.'),
      jsonb_build_object(
        'key','db_size','label','Database Size',
        'value', v_db_bytes,
        'display', pg_size_pretty(v_db_bytes),
        'status','healthy',
        'hint','Total on-disk size. Watch it against the plan''s disk allocation.'),
      jsonb_build_object(
        'key','wraparound','label','Txn Wraparound',
        'value', COALESCE(v_wrap_pct, 0),
        'display', COALESCE(v_wrap_pct, 0) || '%',
        'status', v_wrap_status,
        'hint','Age of oldest un-frozen transactions toward the 2.1bn limit. Autovacuum normally keeps this low.')
    )
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_db_health() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_db_health() TO authenticated;

NOTIFY pgrst, 'reload schema';
