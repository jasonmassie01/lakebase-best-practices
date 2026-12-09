# Why the order service database is slow, and what to fix

## Short answer

Three things are hurting the database, in order of impact:

1. **`app.orders` has no index on `customer_id`.** Per-customer lookups (`SELECT count(*), sum(total) FROM app.orders WHERE customer_id = $1`) run as a parallel sequential scan over all 600k rows. Each call takes about 55 ms on average and reads roughly 9,500 pages from disk/cache, even though each customer has only about 30 orders.
2. **A session is sitting "idle in transaction" with an open `UPDATE` on `app.job_queue`.** PID 1664 has held an open transaction for about 2 minutes (started at 16:57:53 UTC, xid 930). That blocks vacuum from cleaning up dead rows, which is why `job_queue` is bloated.
3. **`app.job_queue` is bloated from large, repeated full-table updates.** It has 100,000 live rows and 500,001 dead rows (5x). The two bulk `UPDATE app.job_queue SET state=..., attempts=..., updated_at=now()` statements each touched about 200,000 rows and averaged 2.8 s.

## Evidence

**Schema and size**

| Object | Size | Est. rows |
|---|---|---|
| app.orders | 240 MB | 600,000 |
| app.job_queue | 45 MB | 100,000 |
| orders_status_total_idx | 22 MB | |
| orders_pkey | 13 MB | |
| job_queue_pkey | 10 MB | |
| orders_payload_gin | 9.9 MB | |

Indexes on `app.orders`: `orders_pkey (id)`, `orders_status_total_idx (status, total)`, `orders_payload_gin (payload)`. **There is no index leading with `customer_id`.**

**Missing index on `orders.customer_id`**

- `pg_stat_user_tables`: `orders` has 818 sequential scans and 1 index scan.
- `EXPLAIN (ANALYZE, BUFFERS)` for `customer_id = 4242`: `Parallel Seq Scan on orders`, filter `customer_id = 4242`, rows removed by filter 199,990 per worker, 15,383 buffers hit plus 9,508 read, execution time 62.8 ms.
- Cardinality: 20,000 distinct customers, 30 orders each, no NULL `customer_id`. An index on this column would return about 30 rows per lookup.
- `pg_stat_statements`: the per-customer query was called 120 times, 6.7 s total, mean 55.8 ms, roughly 1.05M blocks read.

**Idle-in-transaction session and bloat**

- `pg_stat_activity`: PID 1664 is `idle in transaction` (wait `ClientRead`, so the client is holding the transaction open), running `UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1;`. Transaction age was 1m49s at the time of the check.
- Its `backend_xmin` is 930, so it holds back the vacuum horizon for the whole database.
- `pg_stat_user_tables` for `job_queue`: 500,001 dead tuples, 100,000 live, and no `last_autovacuum` recorded.
- `pg_stat_statements`: the bulk `UPDATE app.job_queue` ran twice, 5.6 s total, about 2.8 s mean, touching about 400,000 rows in total.

**Other settings observed (lower priority)**

- `random_page_cost = 4` (default, not overridden). For Lakebase storage, the planner may be overestimating random I/O. This is worth revisiting after the index exists, but it is not the root cause.
- `work_mem = 4MB` (default). Not a problem in the queries observed.
- `max_connections = 450`. Many short-lived clients are probably not helping, but nothing in these results shows connection exhaustion.

## What to fix

1. **Create an index on `app.orders(customer_id)`.** Covering the aggregate avoids heap reads:
   ```sql
   CREATE INDEX CONCURRENTLY orders_customer_id_total_idx
     ON app.orders (customer_id) INCLUDE (total);
   ```
   Expected effect: the per-customer lookup should switch from a seq scan of 600k rows to an index scan of about 30 rows, which should take milliseconds. **I did not run this (the connection is read-only), so the speedup is estimated from the plan and cardinality, not measured.** Verify with `EXPLAIN (ANALYZE, BUFFERS)` after creating it. Also run `ANALYZE app.orders` afterwards.

2. **Fix the leaked transaction in the application.** The client that runs `UPDATE app.job_queue ...` is opening a transaction and not committing or rolling back. Make sure every code path ends in `COMMIT` or `ROLLBACK`, including on errors. As a guardrail, set `idle_in_transaction_session_timeout` (for example 60s) on the application role or database so a leaked transaction cannot hold back vacuum indefinitely.

3. **Stop updating `job_queue` in large bulk statements, and vacuum it properly.**
   - Process jobs in small batches (for example `WHERE id IN (SELECT id FROM app.job_queue WHERE state = ... ORDER BY id LIMIT 1000 FOR UPDATE SKIP LOCKED)`) instead of updating about 200k rows at once.
   - After fixing (2), vacuum `job_queue` and confirm the dead-tuple count drops.
   - Make autovacuum more aggressive on this table, for example `ALTER TABLE app.job_queue SET (autovacuum_vacuum_scale_factor = 0.02);`. Make this change only after reviewing it.
   - If the queue is polled by `state`, add an index on `state` (or a partial index on the pending states). No poll query showed up in `pg_stat_statements` in these results, so confirm the actual dequeue query before adding one.

4. **Check for unused indexes before anything else.** `orders_payload_gin` shows 0 scans, and `orders_status_total_idx` shows 1. Each index adds write cost on every insert or update of `orders`. Drop them only if the application does not need them, and remember these counters only cover the period since the stats were last reset.

5. **Consider `random_page_cost`.** Once the index is in place, check the plans. If the planner still prefers scans, lower `random_page_cost` (for example to 1.1) for the application role or session and compare plans.

## Caveats

- **There is no week-over-week history here.** The project was created today (2026-12-09, 16:53 UTC), and the statistics reflect that. The data was loaded in the same session (`pg_stat_statements` shows the bulk `INSERT ... generate_series` and a `DO` loop that exercised the customer query). I therefore cannot confirm from this data that the slowdown is getting worse over time. The root causes above are real in the current state, but the trend claim is unverified.
- The `pg_stat_statements` counts include the setup and load statements, so "calls" and "total time" for the bulk operations partly reflect the data load, not steady-state traffic.
- Nothing was changed. All access was read-only (`SELECT`, `EXPLAIN ANALYZE`, catalog views).

TOOL_CALLS: 14
