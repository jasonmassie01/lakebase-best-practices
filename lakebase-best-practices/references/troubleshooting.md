# Troubleshooting

Load when: something is slow, failing or erroring. If you have a database connection, run `scripts/health_check.sql` first (read-only) and reason from its output. Related: the file that owns each cited rule ID.

Method: restate the symptom, run the checks in order, stop at the first that explains it, apply the fix, then confirm with the same check.

| ID | Symptom | Checks, in order | Cause and fix |
|---|---|---|---|
| TS-1 | Slow after idle or a restart | 1. Was the compute suspended or restarted (endpoint state, metrics gap)? 2. Cache hit rate since then. 3. Minimum CU against working-set size. | Cold compute cache. Raise the minimum CU to hold the working set (SIZE-1). For latency-sensitive endpoints turn scale to zero off or lengthen the timeout (SIZE-8). |
| TS-2 | Slow in steady state | 1. `EXPLAIN (ANALYZE, BUFFERS)` on the top queries. 2. Missing or unused index. 3. Cache hit rate below target. 4. Statements per request. | Add the supporting index (SCH-3). Raise minimum CU if the cache hit rate is low (SIZE-2). Batch statements (SIZE-9). |
| TS-3 | "Too many connections" | 1. `SHOW max_connections`. 2. Connections by role and application. 3. Minimum CU. 4. Is the pooler in use? 5. Sync pipelines. 6. Pool size times instance count. | Budget exceeded at the minimum compute size (CONN-16, CONN-17, SIZE-5). Move short-lived clients to the pooler (CONN-9), shrink pools, or raise the minimum CU. |
| TS-4 | Logins fail after about an hour | 1. Where the token is fetched. 2. Pool maximum connection lifetime. | Token fetched once at startup. Fetch per new connection (CONN-3) and recycle connections before expiry (CONN-4). |
| TS-5 | "This OAuth login is not supported with pooled connections" | 1. Is the role a group role? 2. Which token is used as the password? | Group roles, workspace tokens and table-permission tokens need the direct hostname (CONN-11). Remove `-pooler` or use a user or service principal role with a credential API token. |
| TS-6 | Credential generation fails for a service principal | 1. Service principal entitlements. 2. Project permission. | Missing "Workspace access" entitlement (CONN-6). |
| TS-7 | Errors only through the pooler | 1. Session `SET`, SQL `PREPARE`, `LISTEN/NOTIFY`, `WITH HOLD` cursors, session advisory locks, temp tables in code or ORM settings. 2. Driver prepared-statement mode. | Session feature in transaction mode (CONN-10, CONN-23). Use the per-transaction form or a direct connection (CONN-19). |
| TS-8 | Synced table stuck or failing | 1. Duplicate or null primary keys in the source. 2. Change feed enabled on the source. 3. Index build in progress on the target. 4. Recent source schema change. 5. Null bytes in strings. | SYNC-3, SYNC-5, SYNC-9, SYNC-10. Fix the source, then refresh or recreate. |
| TS-9 | Change Data Feed is missing a table | 1. Replica identity of the table. 2. Is it partitioned? 3. Is it empty? | Set `REPLICA IDENTITY FULL` (CDF-3). Partitioned tables are not supported (SCH-2). Empty tables appear after the first row. |
| TS-10 | Storage growing faster than data | 1. Long-running and idle-in-transaction sessions. 2. Dead-tuple ratio. 3. Restore window. 4. Non-expiring branches. 5. Snapshots. 6. A full refresh in progress. | SCH-7, COST-4, COST-5, COST-6, SYNC-6. |
| TS-11 | Stale reads on a replica or `-ro` | 1. Replication delay metric. 2. Which code paths read from it. | Replicas and secondaries are eventually consistent. Move read-your-writes paths to the primary (HA-7). |
| TS-12 | Errors during failover or a planned update | 1. Client retry policy. 2. TCP keepalives. 3. Connect timeout. | Connections are terminated and must reconnect (HA-8, CONN-8). |
| TS-13 | Row-level security is not filtering | 1. Connecting role and its BYPASSRLS attribute. 2. Table owner. 3. View ownership and `security_invoker`. | Owners and BYPASSRLS roles bypass policies (SEC-7). Views run as their owner (SEC-8). Test as the application role. |
| TS-14 | Permission denied after a Terraform apply or on a branch | 1. Does the role exist on this branch? 2. Role memberships after the apply. | Role state is per branch (SEC-5). `membership_roles` is a full replacement (TF-7). |
| TS-15 | Pooled clients time out after about 2 minutes | 1. Long or idle-in-transaction sessions. 2. Peak concurrent transactions against the pool. 3. Other roles using the same server. | Pool exhausted (CONN-18, CONN-20, CONN-21). Shorten transactions and set role timeouts (CONN-27). |
| TS-16 | First request after idle fails or is slow | 1. Scale-to-zero setting and timeout. 2. Client connect timeout. 3. Retry on connect. 4. Pool validation of idle connections. | Compute was suspended or the idle connection was closed (CONN-7, CONN-26, SIZE-8). |
| TS-17 | Wrong schema, or another client's settings, through the pooler | 1. Session `SET` (often `search_path`) in code, ORM or a migration tool. | Session settings leak across pooled clients (CONN-22). Use `SET LOCAL`, a role default, or schema-qualified names. |
| TS-18 | Works locally, fails when deployed | 1. Which token is used as the password. 2. Service principal entitlement. 3. Does the role exist on that branch and database? 4. Pooled or direct hostname. | CONN-5, CONN-6, CONN-11, CONN-34. |
| TS-19 | Every client errors at once, then recovers slowly | 1. Recent suspend, resize, update or failover. 2. Retry policy: backoff and jitter. | Reconnect storm (CONN-25, HA-8). Add jittered backoff and cap pool growth. |

## Useful checks

```sql
SHOW max_connections;
SELECT usename, application_name, state, count(*) FROM pg_stat_activity
 WHERE backend_type = 'client backend' GROUP BY 1,2,3 ORDER BY 4 DESC;
SELECT pid, usename, state, now() - xact_start AS xact_age, left(query, 80)
  FROM pg_stat_activity WHERE xact_start IS NOT NULL ORDER BY xact_start LIMIT 10;
```

Statistics reset when a compute suspends or restarts, so recent counters can look empty after a wake-up.

## When to open a support ticket

Open one when the checks point at the platform and not at configuration or code: a compute that does not start, failover that does not complete, a sync pipeline failing with no source-side cause, or errors that persist on a direct connection with a fresh token.

Include: workspace ID, cloud and region, project and endpoint ID, time range with time zone, expected and actual behavior, exact error text, and the health-check output.
