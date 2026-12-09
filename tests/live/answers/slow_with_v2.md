# Order service Lakebase: why it is slow and what to fix

Scope: read-only checks against project `lbp-skill-test`, branch `production`, endpoint `primary` (Postgres 19, database `databricks_postgres`). Nothing was changed. The fixes below are recommendations to run yourselves.

## Summary

Three things explain the slowness, and a fourth makes it worse:

1. **Autovacuum is switched off on `app.job_queue`, and the table has bloated.** It has 500,001 dead rows against 100,000 live rows (83% dead). It has never been vacuumed or auto-analyzed. A scan that returns 0 rows still reads 4,049 buffers.
2. **A billing worker is holding an open transaction.** PID 1664 (`app_billing`, `billing-worker`) has been `idle in transaction` for over 7 minutes after `UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1;`. It holds row and table locks on `job_queue`. Its idle-in-transaction timeout is set to 0, which disables it.
3. **No index on `app.orders(customer_id)`.** The per-customer query is a parallel sequential scan of all 600,000 rows. It runs about 56 ms mean and reads 10,305 buffers from outside cache, because the 240 MB table is larger than the 128 MB `shared_buffers`.
4. **No index that serves the queue poll.** `WHERE state = 'queued' ORDER BY id LIMIT 50` is a sequential scan of `job_queue`. There is no index on `state`.

Connections are not the problem: 8 of 450 (1.8%).

## Findings, ranked

### Critical

**C1. Idle-in-transaction billing worker, timeout disabled (CONN-27, TS-10, TS-15)**
- Evidence: pid 1664, role `app_billing`, `xact_start` 16:57:53 UTC, state `idle in transaction`, locks: `RowExclusiveLock` on `job_queue` and `job_queue_pkey`, plus a `transactionid` lock.
- `app_billing` has `rolconfig = {idle_in_transaction_session_timeout=0}`. Zero means disabled. The health check reported `has_idle_in_txn_timeout = t` because the setting exists. It is not an effective timeout.
- Cause: the worker runs an UPDATE and does not commit or roll back. Its open transaction blocks other writers to that row and can hold back vacuum cleanup of `job_queue`.
- Fix (application): commit or roll back in every code path, including error paths. Batch the work and keep transactions short.
- Fix (database), safe to apply:
  ```sql
  ALTER ROLE app_billing SET idle_in_transaction_session_timeout = '60s';
  ```
- Confirm: `SELECT pid, state, now() - state_change FROM pg_stat_activity WHERE usename = 'app_billing';` should show no session idle in transaction for more than a minute.

**C2. Autovacuum disabled on `app.job_queue`; table bloated (SCH-6, SCH-7)**
- Evidence: `reloptions = {autovacuum_enabled=false}`; 500,001 dead vs 100,000 live; no autovacuum or autoanalyze has run. Bulk updates produced the dead rows: two statements updating 400,000 rows, mean about 2.8 s each.
- Fix:
  ```sql
  ALTER TABLE app.job_queue SET (autovacuum_enabled = true);
  VACUUM (ANALYZE) app.job_queue;
  ```
  Run the VACUUM after C1 is fixed, otherwise the open transaction limits what can be reclaimed.
- For bulk status changes on the queue, update in smaller batches so each batch creates fewer dead rows at once.

### Performance

**P1. Missing index on `app.orders(customer_id)` (TS-2, SCH-3)**
- Evidence: the plan for `SELECT count(*), sum(total) FROM app.orders WHERE customer_id = 4242` is a Parallel Seq Scan that removes 199,990 rows by filter. Execution time 63.8 ms. Across the workload, 120 calls average 55.8 ms (6.7 s total). Existing indexes on `orders` are `orders_pkey`, `orders_status_total_idx (status, total)`, and `orders_payload_gin`. None starts with `customer_id`.
- Fix (use CONCURRENTLY to avoid blocking writes on the 600k-row table):
  ```sql
  CREATE INDEX CONCURRENTLY orders_customer_id_total_idx
    ON app.orders (customer_id) INCLUDE (total);
  ANALYZE app.orders;
  ```
  The `INCLUDE (total)` lets the `count(*), sum(total)` query use an index-only scan once the visibility map is current.
- Confirm: re-run `EXPLAIN (ANALYZE, BUFFERS)` on the query. Expect an Index Only Scan and a few buffers.

**P2. No index for the queue poll on `app.job_queue` (TS-2, SCH-3)**
- Evidence: `SELECT id FROM app.job_queue WHERE state='queued' ORDER BY id LIMIT 50` is a Seq Scan with `Filter: (state = 'queued')` and 4,049 buffer reads, 10.8 ms. The table currently has 0 queued rows, all 100,000 are `done`, so the scan removes everything.
- Fix (partial index matches the poll exactly and stays small):
  ```sql
  CREATE INDEX CONCURRENTLY job_queue_queued_id_idx
    ON app.job_queue (id) WHERE state = 'queued';
  ```
- Note: after C2 the table will be smaller, but this index is what keeps the poll from scanning `done` rows as the table grows.

### Operational

**O1. Unused GIN index `orders_payload_gin` (SCH-4)**
- Evidence: 0 scans, 9,856 kB. Every write to `orders` maintains it.
- Caveat: the counters cover only the 10 minutes since the compute started (16:54:32 UTC). Do not drop it on this evidence. Check again after a representative workload period, then drop it with `DROP INDEX CONCURRENTLY app.orders_payload_gin;` after you confirm.

**O2. Least-privilege for `app_billing` (SEC-2, CONN-31)**
- `app_billing` has `bypass_rls`, `create_role`, and `create_db`. A billing worker should have none of these. Remove them after confirming the worker does not need them.

**O3. Row-level security on `app.tenant_data` is enabled but not forced (SEC-7)**
- The owner, `owner@example.com`, has `bypass_rls`, so policies do not apply to the owner. Use `ALTER TABLE app.tenant_data FORCE ROW LEVEL SECURITY;` if policies must apply to the owner too. Test as the application role.

**O4. Other items from the health check (lower priority)**
- Tables without a primary key: `audit_events`, `events`, `events_apac`, `events_eu`, `events_us`. This matters only if they are synced or used with Change Data Feed (SCH-12, SYNC-3).
- `events` is partitioned (3 partitions). Change Data Feed does not support partitioned tables (SCH-1, SCH-2).
- `session_cache` is UNLOGGED (SCH-9). Its contents are lost on restart or suspend. Confirm that is intended.

## What could not be confirmed

- **"Getting worse this week" cannot be checked from this database.** The project was created 2026-12-09 at 16:53:56 UTC and the compute started at 16:54:32 UTC. There is no history here. The figures are a snapshot from a freshly seeded test project. Use the Lakebase metrics for the trend.
- Statistics reset when the compute suspends or restarts, so the scan counts and dead-row counts cover only the 10 minutes since start. The bloat and missing-index findings are visible in the plans and table settings, not only in the counters.
- The idle transaction may not hold the xmin horizon. Its `backend_xmin` is null. The cleanup effect is a likely cause, not a confirmed one.

## Verify after fixes

1. `SELECT pid, usename, state, now() - state_change FROM pg_stat_activity WHERE state LIKE 'idle in transaction%';` returns no long-idle sessions.
2. `SELECT relname, n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE schemaname = 'app';` shows `job_queue` dead rows dropping after VACUUM.
3. `EXPLAIN (ANALYZE, BUFFERS)` on the `customer_id` query shows an index scan, and on the queue poll shows the partial index.

Rule IDs are cited from `references/troubleshooting.md` and from the labels in the health-check output. The rule texts for SCH-3, SCH-4, SCH-6, SCH-7, CONN-31, and SEC-2 are in `schema-review.md` and `security.md`, which I did not open. The fixes above are standard PostgreSQL recommendations and should be checked against those files.

FILES_LOADED: SKILL.md, references/troubleshooting.md
TOOL_CALLS: 5
