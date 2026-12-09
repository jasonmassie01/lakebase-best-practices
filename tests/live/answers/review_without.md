# Go-live review: Lakebase project `lbp-skill-test` (order and billing services)

Scope: read-only review of the project settings (`lbinfo.sh`) and the `production` branch database (`lbsql.sh`). Nothing was changed. Findings come from catalog queries, `pg_stat_*` views, and `EXPLAIN` (no `ANALYZE`). The project display name reads "skill seeded-fault tests, delete after", so confirm this is the project you intend to take live before acting on anything below.

## Blockers (fix before go-live)

1. **Billing role can rewrite or erase the audit trail.** `app_billing` holds `arwdDxtm` (SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER) on every app table, including `app.audit_events` (50,000 rows). Revoke UPDATE, DELETE and TRUNCATE on `audit_events` and make it insert-only for the service role. Give the billing service only the DML it needs on `orders`, `customers` and `job_queue`.

2. **`app_billing` bypasses row-level security.** The role has `rolbypassrls = true` and `rolcreatedb = true`. `app.tenant_data` has RLS enabled with policy `tenant_isolation` (`tenant_id = current_setting('app.tenant_id')`), but this role ignores it. Remove BYPASSRLS and CREATEDB from `app_billing`, and set `FORCE ROW LEVEL SECURITY` on the tenant tables if the table owner's access also needs to be restricted. Note that `tenant_data.secret` is plaintext.

3. **Hot billing lookup is a sequential scan.** `orders` has 600,000 rows and no index on `customer_id`. `EXPLAIN` on `WHERE customer_id = ...` shows a Parallel Seq Scan. `pg_stat_statements` shows that query at a mean of about 56 ms over 120 calls. `pg_stat_user_tables` shows 821 seq scans against 1 index scan for `orders`. Fix: `CREATE INDEX CONCURRENTLY orders_customer_id_idx ON app.orders (customer_id);`. `customer_id` is also nullable, has no foreign key to `customers`, and no constraint. Add the FK once the index is in place (no orphans exist today, so it will validate).

4. **`job_queue` is not being vacuumed, and a transaction is holding it open.**
   - `job_queue` has `autovacuum_enabled=false` in its reloptions.
   - It has 100,000 live rows and 500,001 dead tuples. `last_autovacuum` is NULL.
   - A `billing-worker` session (pid 1664, `app_billing`) has been `idle in transaction` on `UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1` for about 3 minutes, holding a RowExclusiveLock and a transaction ID. Even with autovacuum on, this session would keep dead rows from being cleaned.
   - `job_queue` has no index on `state`. The queued-work lookup is a Seq Scan on the whole table.
   - Fix: re-enable autovacuum on `job_queue` (`ALTER TABLE app.job_queue SET (autovacuum_enabled = true)`, which needs the table owner), run a one-off `VACUUM (ANALYZE)`, add an index on `(state, id)` for the queue poll, and fix the worker so it commits or rolls back promptly. The server's `idle_in_transaction_session_timeout` is 300 s, so this session will be killed by the timeout, but the application pattern itself is wrong.

5. **Production branch is not protected, and the endpoint is too small for a billing service.**
   - Branch `production` has `is_protected: false`. Protect it so it cannot be deleted or reset by accident.
   - Endpoint `primary` autoscales between 0.5 and 2 CU (about 4 GB RAM at the top end). Raise the ceiling to a size you have load-tested against the real order and billing peak.
   - `suspend_timeout_duration` is 600 s, so the compute suspends after 10 idle minutes and the next order or billing request pays a cold start. Disable suspend for the production endpoint.
   - `max_connections` is 450 on a 2 CU ceiling. Put connections behind the pooler where the auth method allows it, and size the application pool to a small number.

## Should fix before go-live

6. **Events partition layout has no default partition.** `app.events` is list-partitioned on `region` with only `apac`, `eu` and `us` partitions. A row with any other region, or a NULL region, will fail to insert. Add a `DEFAULT` partition or enforce the region list at the application layer. `events` itself is empty today, so this is latent.

7. **No primary-key generation on any table.** `orders.id`, `customers.id`, `job_queue.id`, `tenant_data.id` and `documents.id` are `NOT NULL` with no default, and there are no sequences in the `app` schema. The application must supply every id. Confirm that the order and billing services generate unique ids (for example, identity columns or a sequence per service) before go-live.

8. **Missing constraints on order data.** `orders.status`, `orders.total`, `orders.customer_id` and `orders.created_at` are all nullable. `status` has no check constraint. 120 orders have `total = 0`. Confirm whether zero-value orders are valid, and add NOT NULL and CHECK constraints for the rest.

9. **Logging is off.** `log_min_duration_statement = -1`, so slow queries are not logged. Set a threshold (for example 500 ms) so the regression in item 3 shows up in logs.

10. **Login method.** `enable_pg_native_login` is true. Prefer OAuth for the service roles (token lifetime is checked only at login, so account for that in the rotation plan). Keep native passwords only for break-glass use.

## Lower priority, not blocking

- `session_cache` has no index on `updated_at` for expiry cleanup. It has 5,000 rows, so this will matter only as it grows.
- `documents` stores embeddings as `jsonb` and as an array column (`embedding_v2`) with no vector index. This is outside the order and billing scope.
- `orders_payload_gin` (GIN on `payload`) costs writes on a 600k-row table. Keep it only if a query uses `payload @>` or `?`. The sampled queries do not.
- `history_retention_duration` is 7 days, which is fine for point-in-time recovery, but confirm it meets your retention policy for billing records.

## What looked fine

- PostgreSQL 19.0, SSL on, password encryption `scram-sha-256`, `wal_level = logical`.
- `statement_timeout` is 60 s and `idle_in_transaction_session_timeout` is 300 s.
- No orphaned orders (every `customer_id` exists in `customers`), no NULL or negative totals, and `status` values are evenly distributed.
- The `tenant_data` RLS policy fails closed for roles that do not bypass RLS (an unset `app.tenant_id` returns no rows).

## Suggested order of work

1. Revoke the audit-table privileges and remove BYPASSRLS and CREATEDB from `app_billing` (items 1 and 2).
2. Add the `orders.customer_id` index and the `job_queue(state, id)` index, then fix autovacuum and the idle transaction on `job_queue` (items 3 and 4).
3. Protect the production branch, resize the endpoint, disable suspend, and set up the pooler (item 5).
4. Work through items 6 to 10 and the lower-priority list.

Caveat: these are read-only observations. I did not test writes, failover, or the pooler path, and I did not check the Lakebase docs for the exact supported values of the endpoint and logging settings, so confirm those before changing them.

TOOL_CALLS: 16
