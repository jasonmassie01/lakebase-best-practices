-- Lakebase Postgres health check. Read-only. Safe on production.
-- Run:  psql -X -f health_check.sql "<connection string>"
-- Works on PostgreSQL 16 to 19 without superuser. For full session detail,
-- run as a role that has pg_monitor (databricks_superuser has it).
-- Runs in one READ ONLY transaction with short timeouts and rolls back.
-- Counters reset when a compute suspends or restarts, so "unused" and
-- "never vacuumed" results are only meaningful after some uptime.

\set ON_ERROR_ROLLBACK on
\pset pager off
\pset null '-'

BEGIN READ ONLY;
SET LOCAL statement_timeout = '15s';
SET LOCAL lock_timeout = '2s';

\echo
\echo '== 1. Server (SIZE-11, SIZE-5) =='
SELECT current_setting('server_version')                  AS server_version,
       current_setting('max_connections')                 AS max_connections,
       current_setting('shared_buffers')                  AS shared_buffers,
       pg_is_in_recovery()                                AS is_read_only_compute,
       pg_postmaster_start_time()                         AS started_at,
       now() - pg_postmaster_start_time()                 AS uptime,
       current_database()                                 AS database,
       current_user                                       AS connected_as;

\echo
\echo '== 2. Connections by role, application and state (CONN-16, CONN-28, CONN-36) =='
\echo '   Roles such as cloud_admin are platform sessions, not application clients.'
SELECT coalesce(usename, '(hidden)')          AS role,
       coalesce(application_name, '')         AS application_name,
       coalesce(state, '(hidden)')            AS state,
       count(*)                               AS connections,
       round(100.0 * count(*) / current_setting('max_connections')::int, 1) AS pct_of_limit
FROM pg_stat_activity
WHERE backend_type = 'client backend'
GROUP BY 1, 2, 3
ORDER BY connections DESC
LIMIT 40;

\echo
\echo '== 3. Connection total against the limit (CONN-16, CONN-36) =='
SELECT count(*)                                AS client_connections,
       current_setting('max_connections')::int AS max_connections,
       round(100.0 * count(*) / current_setting('max_connections')::int, 1) AS pct_of_limit
FROM pg_stat_activity
WHERE backend_type = 'client backend';

\echo
\echo '== 4. Oldest connections (CONN-7) =='
SELECT pid, usename AS role, application_name, state,
       date_trunc('second', now() - backend_start) AS connection_age
FROM pg_stat_activity
WHERE backend_type = 'client backend'
ORDER BY backend_start
LIMIT 10;

\echo
\echo '== 5. Long-running and idle-in-transaction sessions (SCH-7, CONN-21, CONN-27) =='
SELECT pid, usename AS role, application_name, state,
       date_trunc('second', now() - xact_start)   AS transaction_age,
       date_trunc('second', now() - state_change) AS in_state_for,
       left(query, 80)                            AS query_start
FROM pg_stat_activity
WHERE backend_type = 'client backend'
  AND pid <> pg_backend_pid()
  AND xact_start IS NOT NULL
  AND now() - xact_start > interval '1 minute'
ORDER BY xact_start
LIMIT 20;

\echo
\echo '== 6. Login roles without timeouts set at role level (CONN-27) =='
WITH cfg AS (
  SELECT s.setrole, unnest(s.setconfig) AS setting
  FROM pg_db_role_setting s
  WHERE s.setrole <> 0
)
SELECT r.rolname AS role,
       EXISTS (SELECT 1 FROM cfg c WHERE c.setrole = r.oid
               AND c.setting LIKE 'statement_timeout=%')                    AS has_statement_timeout,
       EXISTS (SELECT 1 FROM cfg c WHERE c.setrole = r.oid
               AND c.setting LIKE 'idle_in_transaction_session_timeout=%')  AS has_idle_in_txn_timeout,
       r.rolconnlimit AS connection_limit
FROM pg_roles r
WHERE r.rolcanlogin
  AND r.rolname !~ '^pg_'
ORDER BY r.rolname
LIMIT 100;

\echo
\echo '== 7. Login roles and broad privileges (SEC-2, CONN-31) =='
\echo '   Password presence is not readable without superuser. Check the'
\echo '   project and endpoint password-login settings in the Lakebase UI or API.'
SELECT r.rolname AS role, r.rolbypassrls AS bypass_rls, r.rolcreaterole AS create_role,
       r.rolcreatedb AS create_db, r.rolreplication AS replication, r.rolvaliduntil AS valid_until,
       (SELECT string_agg(g.rolname, ', ' ORDER BY g.rolname)
          FROM pg_auth_members m JOIN pg_roles g ON g.oid = m.roleid
         WHERE m.member = r.oid) AS member_of
FROM pg_roles r
WHERE r.rolcanlogin
  AND r.rolname !~ '^pg_'
ORDER BY r.rolname
LIMIT 100;

\echo
\echo '== 8. Tables with many dead rows or no recent autovacuum (SCH-6, SCH-7) =='
SELECT s.schemaname, s.relname, s.n_live_tup, s.n_dead_tup,
       round(100.0 * s.n_dead_tup / nullif(s.n_live_tup + s.n_dead_tup, 0), 1) AS dead_pct,
       s.last_autovacuum, s.last_vacuum,
       coalesce(array_to_string(c.reloptions, ', '), '') AS table_settings
FROM pg_stat_user_tables s
JOIN pg_class c ON c.oid = s.relid
WHERE n_dead_tup > 1000
  AND (n_dead_tup > 0.2 * (n_live_tup + n_dead_tup)
       OR coalesce(greatest(last_autovacuum, last_vacuum), 'epoch'::timestamptz)
          < now() - interval '7 days')
ORDER BY n_dead_tup DESC
LIMIT 20;

\echo
\echo '== 8b. Tables with autovacuum switched off (SCH-6) =='
SELECT n.nspname AS schema_name, c.relname AS table_name,
       array_to_string(c.reloptions, ', ') AS table_settings
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'm')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND EXISTS (SELECT 1 FROM unnest(c.reloptions) o
              WHERE lower(o) IN ('autovacuum_enabled=false', 'autovacuum_enabled=off', 'autovacuum_enabled=0'))
ORDER BY 1, 2;

\echo
\echo '== 8c. Large tables read mostly by sequential scan: likely missing index (SCH-3) =='
SELECT schemaname, relname, seq_scan, seq_tup_read, coalesce(idx_scan, 0) AS idx_scan,
       n_live_tup, pg_size_pretty(pg_relation_size(relid)) AS table_size
FROM pg_stat_user_tables
WHERE n_live_tup > 50000
  AND seq_scan > 20
  AND seq_scan > 5 * coalesce(idx_scan, 0)
ORDER BY seq_tup_read DESC
LIMIT 10;

\echo
\echo '== 8d. Top statements by total time, if pg_stat_statements is installed (SCH-3, SIZE-9) =='
SELECT to_regclass('pg_stat_statements') IS NOT NULL AS has_pgss \gset
\if :has_pgss
SELECT calls, round(total_exec_time::numeric, 0) AS total_ms, round(mean_exec_time::numeric, 1) AS mean_ms,
       rows, shared_blks_read, left(regexp_replace(query, '\s+', ' ', 'g'), 110) AS query
FROM pg_stat_statements
WHERE query !~* '^(begin|commit|rollback|set|show) '
ORDER BY total_exec_time DESC
LIMIT 10;
\else
\echo '   pg_stat_statements is not installed in this database. CREATE EXTENSION pg_stat_statements to collect statement statistics.'
\endif

\echo
\echo '== 9. Indexes never scanned since statistics were reset (SCH-4) =='
SELECT s.schemaname, s.relname AS table_name, s.indexrelname AS index_name,
       pg_size_pretty(pg_relation_size(s.indexrelid)) AS index_size
FROM pg_stat_user_indexes s
JOIN pg_index i ON i.indexrelid = s.indexrelid
WHERE s.idx_scan = 0
  AND NOT i.indisunique
  AND NOT i.indisprimary
ORDER BY pg_relation_size(s.indexrelid) DESC
LIMIT 20;

\echo
\echo '== 10. Tables without a primary key (SCH-12, SYNC-3) =='
SELECT n.nspname AS schema_name, c.relname AS table_name
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname !~ '^pg_'
  AND NOT EXISTS (SELECT 1 FROM pg_constraint k
                  WHERE k.conrelid = c.oid AND k.contype = 'p')
ORDER BY 1, 2
LIMIT 50;

\echo
\echo '== 11. Unlogged tables: contents are lost on restart or suspend (SCH-9) =='
SELECT n.nspname AS schema_name, c.relname AS table_name
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r'
  AND c.relpersistence = 'u'
  AND n.nspname !~ '^pg_'
ORDER BY 1, 2
LIMIT 50;

\echo
\echo '== 12. Replica identity by schema: Change Data Feed needs FULL (CDF-3) =='
SELECT n.nspname AS schema_name,
       count(*)                                         AS tables,
       count(*) FILTER (WHERE c.relreplident = 'f')     AS replica_identity_full,
       count(*) FILTER (WHERE c.relreplident <> 'f')    AS not_full,
       count(*) FILTER (WHERE c.relkind = 'p')          AS partitioned_parents
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname !~ '^pg_'
GROUP BY 1
ORDER BY 1;

\echo
\echo '== 13. Partitioned tables: not supported by Change Data Feed (SCH-1, SCH-2) =='
SELECT n.nspname AS schema_name, c.relname AS table_name,
       (SELECT count(*) FROM pg_inherits h WHERE h.inhparent = c.oid) AS partitions
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'p'
  AND n.nspname !~ '^pg_'
ORDER BY 1, 2
LIMIT 50;

\echo
\echo '== 14. HEURISTIC: embedding-like columns stored as jsonb or arrays (SRCH-1) =='
\echo '   Matched on column name only. Confirm before acting.'
SELECT n.nspname AS schema_name, c.relname AS table_name, a.attname AS column_name,
       format_type(a.atttypid, a.atttypmod) AS data_type
FROM pg_attribute a
JOIN pg_class c ON c.oid = a.attrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_type t ON t.oid = a.atttypid
WHERE a.attnum > 0
  AND NOT a.attisdropped
  AND c.relkind IN ('r', 'p')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname !~ '^pg_'
  AND a.attname ~* '(embed|vector)'
  AND t.typname IN ('jsonb', 'json', '_float4', '_float8', '_numeric')
ORDER BY 1, 2, 3
LIMIT 50;

\echo
\echo '== 15. Installed extensions (SCH-10) =='
SELECT extname AS extension, extversion AS version
FROM pg_extension
ORDER BY 1;

\echo
\echo '== 16. Database size and largest tables (SIZE-1, COST-2) =='
SELECT pg_size_pretty(pg_database_size(current_database())) AS database_size;

SELECT n.nspname AS schema_name, c.relname AS table_name,
       pg_size_pretty(pg_total_relation_size(c.oid)) AS total_size,
       pg_size_pretty(pg_indexes_size(c.oid))        AS index_size,
       c.reltuples::bigint                           AS estimated_rows
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r'
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname !~ '^pg_'
ORDER BY pg_total_relation_size(c.oid) DESC
LIMIT 10;

\echo
\echo '== 17. Row-level security: tables with RLS enabled but not forced (SEC-7) =='
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced,
       pg_get_userbyid(c.relowner) AS owner
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p')
  AND c.relrowsecurity
  AND n.nspname !~ '^pg_'
ORDER BY 1, 2
LIMIT 50;

ROLLBACK;
\echo
\echo 'Done. Nothing was changed.'
