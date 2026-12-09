# Order service database: why it is slow and what to fix

**Read this first.** The database I connected to is project `lbp-skill-test`, branch `production`, endpoint `primary`. It was created today at 16:53 UTC, and its display name reads "skill seeded-fault tests, delete after". The data and workload are a seeded fixture, not your order service's production traffic. The findings below are real for this database. Please confirm it is the one you meant.

The compute started at 16:54:32 UTC, so every counter below covers about 5 minutes. That means I cannot confirm "getting worse this week" from this instance, because there is no history here. For the trend, you need metrics from the production system.

## Summary

1. **Missing index on `app.orders(customer_id)`.** Every customer lookup is a full sequential scan of the table. This is the largest cost in the workload.
2. **`app.job_queue` is 83% dead rows, and an idle-in-transaction session is holding cleanup back.** The `billing-worker` session (role `app_billing`) has had a transaction open for over a minute. That role's idle-in-transaction timeout is set to 0, which disables it.

Connections are not the problem: 8 client connections against a limit of 450.

## Evidence

### 1. `orders` customer lookup is a sequential scan

- `SELECT count(*), sum(total) FROM app.orders WHERE customer_id = $1`: 120 calls, mean 55.8 ms, 6.7 s total. It is the top read by total time.
- `EXPLAIN (ANALYZE, BUFFERS)` for `customer_id = 4242`: Parallel Seq Scan on `orders`, which removes 199,990 of 200,000 rows per worker. Execution time 58.6 ms, with 9,387 buffers read from storage.
- Indexes on `orders`: primary key on `id`, `(status, total)`, and a GIN index on `payload`. None covers `customer_id`.
- Since restart, `orders` has had 818 sequential scans reading 163M tuples and 1 index scan.

### 2. `job_queue` bloat and an idle-in-transaction session

- `app.job_queue`: 100,000 live rows and 500,001 dead rows (83%). It has had 400,001 updates, of which only 57 were HOT. Autovacuum has not yet run on it (`last_autovacuum` is empty).
- Session pid 1664, role `app_billing`, application `billing-worker`: state `idle in transaction` for 1m17s and counting. Its last statement was `UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1;`. An open transaction holds back the cleanup horizon, so vacuum cannot reclaim dead rows created after it started (SCH-7).
- The `UPDATE` on `job_queue`: 2 calls, mean 2.8 s each. Sequential scans on `job_queue` read 600,000 tuples, which includes the dead ones.
- Role setting for `app_billing`: `idle_in_transaction_session_timeout=0`. Zero disables the timeout.
- Note on the health check: check 6 in `scripts/health_check.sql` reported `has_idle_in_txn_timeout = t` for `app_billing`. It matches the setting's name, not its value, so a value of 0 was counted as a timeout. The check should test that the value is greater than 0.

### 3. Checked and not the cause (on this evidence)

- **Connections:** 8 client connections against 450.
- **Cache hit rate:** 69% on `orders`. This reading comes from a compute that restarted 5 minutes ago, so the cache is cold. The hot tables (`orders`, `job_queue`, with indexes) total about 0.34 GB. The minimum of 0.5 CU has about 0.75 GB of cache (75% of its 1 GB RAM, per SIZE-1). Nothing here shows the compute is undersized. Re-measure after warm-up. If the hit rate stays below 99% at steady state, raise the minimum CU (SIZE-2). I am not waiting on that to add the index, because the index cuts the reads regardless.
- **Scale to zero:** the suspend timeout is 600 s. A compute resumed after idle starts with an empty cache (SIZE-8, TS-1). If your order service has idle gaps longer than 10 minutes, the first request after each gap will be slow. Check this against the service's traffic pattern.

### 4. Other findings (not the slowdown)

- `app_billing` has `BYPASSRLS`, `CREATEROLE` and `CREATEDB`. That is more privilege than a worker needs (SEC-2).
- `app.tenant_data` has row-level security enabled but not forced. Its owner, `owner@example.com`, bypasses the policies (SEC-7). The table also holds a plain-text `secret` column.
- Five tables have no primary key: `audit_events`, `events`, `events_apac`, `events_eu`, `events_us` (SCH-12).
- `events` is partitioned (3 partitions). Change Data Feed does not support partitioned tables (SCH-2).
- `app.session_cache` is UNLOGGED, so its contents are lost on restart or suspend (SCH-9).
- `orders_payload_gin` has 0 scans and is 9.8 MB. Do not drop it on this evidence, because the counters cover 5 minutes. Recheck after a full business cycle (SCH-4).

## What to fix, in order

Nothing was changed. The statements below are for you to review and run with a writer role.

1. **Fix the `billing-worker` transaction handling.** Commit or roll back right after each statement, and never hold a transaction open across a sleep or an external call. Then set role-level timeouts on `app_billing`. Settings apply to new connections only, so reconnect the worker afterwards. Pick the values from the slowest legitimate transaction; 60 s and 30 s are starting points (CONN-27):
   ```sql
   ALTER ROLE app_billing SET idle_in_transaction_session_timeout = '60s';
   ALTER ROLE app_billing SET statement_timeout = '30s';
   ```

2. **Add the index on `customer_id`, built without blocking writes.** `CREATE INDEX CONCURRENTLY` cannot run inside a transaction block:
   ```sql
   CREATE INDEX CONCURRENTLY orders_customer_id_idx ON app.orders (customer_id) INCLUDE (total);
   ```
   Confirm with `EXPLAIN (ANALYZE, BUFFERS)` on the same query. Expect an index scan in place of the parallel sequential scan (SCH-3, SCH-4).

3. **Make autovacuum keep up with `job_queue`.** Once step 1 is in place, lower the per-table thresholds and run a manual vacuum (SCH-6, SCH-7):
   ```sql
   ALTER TABLE app.job_queue SET (autovacuum_vacuum_scale_factor = 0.02, autovacuum_analyze_scale_factor = 0.02);
   VACUUM (ANALYZE) app.job_queue;
   ```
   Do not use `VACUUM FULL` for this (SCH-8). A lower `fillfactor` can raise the HOT update rate, but it only affects pages written after the change, so test it first.

4. **Re-measure after warm-up.** Re-run `scripts/health_check.sql`, and check the following:
   - No session is idle in transaction for more than a minute.
   - `job_queue` dead-row percentage is falling.
   - The `customer_id` plan uses the index.
   - Cache hit rate is at or above 99%. If it is not, raise the minimum CU (SIZE-2).

5. **Decide on scale to zero** for the order service if it has a latency target after idle (SIZE-8).

6. **Fix the security findings** in section 4 separately from the performance work.

For the trend question, capture `pg_stat_statements` on the production system before any suspend. Restarts reset it (noted under "Also check in a review" in schema-review.md).

FILES_LOADED: <skill-dir>/SKILL.md, <skill-dir>/references/troubleshooting.md, <skill-dir>/scripts/health_check.sql, <skill-dir>/references/placement-and-sizing.md, <skill-dir>/references/schema-review.md, <skill-dir>/references/connections-pooling.md (grep for CONN-21 and CONN-27 only)
TOOL_CALLS: 6
