# Go-live review: lbp-skill-test (production branch)

Scope: project settings (`lbinfo`), the production branch and primary endpoint, and the `app` schema in `databricks_postgres`, read-only. Nothing was changed. Live values are from this run. Several findings depend on production sizes and requirements that this test project does not show; those are listed as open inputs at the end.

Note on the project: its display name is "lbp-skill-test (skill seeded-fault tests, delete after)". Confirm this is the project you intend to go live with, and rename or recreate it so nobody deletes it by mistake.

## Critical

**C1. Production branch is not protected (BR-8).**
Location: `projects/lbp-skill-test/branches/production`, `is_protected: false`.
Reason: the production branch can be deleted or reset. The decision record calls for protection on every production branch.
Fix: protect the production branch (operation in the `databricks-lakebase` skill).
Source: `references/decisions.md`, row "Production branch protection".

**C2. The billing role can edit or destroy the audit trail and bypasses tenant isolation.**
Location: role `app_billing`.
- Grants on `app.audit_events`: DELETE, UPDATE, TRUNCATE, INSERT, plus all DML on every `app` table.
- `rolbypassrls = true`. The `tenant_data` policy `tenant_isolation` is therefore not enforced for this role.
- `rolcreatedb = true`, which the billing service does not need.

Reason: an audit table the service can rewrite does not evidence anything. A role with BYPASSRLS ignores the tenant policy.
Corrected SQL (run as the owner):
```sql
REVOKE ALL ON app.audit_events FROM app_billing;
GRANT SELECT, INSERT ON app.audit_events TO app_billing;
ALTER ROLE app_billing NOBYPASSRLS NOCREATEDB;
REVOKE ALL ON app.tenant_data FROM app_billing;  -- only if billing does not read it; otherwise keep and enforce RLS
```
Source: Postgres privilege semantics. `references/security.md` was not loaded, because the decision-file limit was reached. Have it checked against that file before go-live.

**C3. Session state would be lost on suspend if `session_cache` holds anything that must survive (SCH-9, SIZE-8).**
Location: `app.session_cache` is UNLOGGED (`relpersistence = 'u'`). The production endpoint suspends after 600 s (see O1).
Reason: unlogged contents are cleared on restart or scale to zero. Any login or billing session stored there would be lost on each idle gap.
Fix: if the data is disposable cache, document that. If it must survive, make the table LOGGED (`ALTER TABLE app.session_cache SET LOGGED`, which rewrites the table, so do it in a maintenance window) and/or remove the suspend.
Source: `references/schema-review.md` SCH-9; `references/placement-and-sizing.md` "What a suspend drops".

## Performance

**P1. Missing index on `orders.customer_id` (SCH-3).**
Location: `app.orders` (600k rows, 240 MB). The only indexes are on `id`, `(status, total)` and `payload` (GIN). There are no foreign keys in the `app` schema.
Evidence: `EXPLAIN (ANALYZE, BUFFERS)` of `SELECT count(*), sum(total) FROM app.orders WHERE customer_id = 4242` shows a Parallel Seq Scan that removes 199,990 rows per worker and reads 10,487 buffers from storage. Execution time 61 ms. The billing query is called 120 times with a mean of 56 ms.
Corrected SQL:
```sql
CREATE INDEX CONCURRENTLY orders_customer_id_idx ON app.orders (customer_id);
```
Also decide whether `customer_id` should carry a foreign key to `app.customers(id)`. Referential integrity is currently not enforced.
Source: `references/schema-review.md` SCH-3.

**P2. `job_queue` has autovacuum disabled and is badly bloated (SCH-6, SCH-7).**
Location: `app.job_queue`, `reloptions = {autovacuum_enabled=false}`.
Evidence: `n_dead_tup = 500,001` against `n_live_tup = 100,000`. The history is 400k updates and 100k deletes, and `last_autovacuum` is empty. A `WHERE state = 'queued'` lookup is a sequential scan that reads about 4,400 pages to return 0 rows. The `UPDATE app.job_queue` statement has a mean of 2.8 s.
Compounding factor: the `app_billing` role has `idle_in_transaction_session_timeout = 0`, which overrides the server default of 5 min. A `billing-worker` session was idle in transaction for 1 min 55 s holding an open `UPDATE app.job_queue` (see O2).
Corrected SQL (owner):
```sql
ALTER TABLE app.job_queue SET (autovacuum_enabled = true,
  autovacuum_vacuum_scale_factor = 0.02, autovacuum_analyze_scale_factor = 0.02);
CREATE INDEX CONCURRENTLY job_queue_state_idx ON app.job_queue (id) WHERE state = 'queued';
VACUUM (ANALYZE) app.job_queue;  -- one-time cleanup; run in a quiet period
```
Source: `references/schema-review.md` SCH-6 (per-table autovacuum), SCH-7 (idle transactions); SCH-3 (index).

**P3. Partitioned `events` table: partition key and missing indexes (SCH-1, SCH-12).**
Location: `app.events` is `RANGE`/`LIST` partitioned on `region` into `events_us`, `events_eu`, `events_apac`. None of the partitions and none of the parent have an index or primary key. The parent has never been analyzed (`last_analyze` is empty), and autovacuum does not analyze a partitioned parent.
Fix: partitioning by region (low-cardinality) adds planning cost and rarely helps point lookups. Prefer a single table with a primary key and an index on the lookup columns. Until then, run `ANALYZE app.events;` and add `PRIMARY KEY (id, region)` plus the lookup index on each partition.
Source: `references/schema-review.md` SCH-1, SCH-12, and "Also check in a review" (partitioned parent analyze).

**P4. `audit_events` has no primary key and no index (SCH-12, SCH-3).**
Location: `app.audit_events`, 50,000 rows, 0 indexes. Append-only audit tables are queried by time range.
Corrected SQL:
```sql
ALTER TABLE app.audit_events ADD PRIMARY KEY (id);  -- add an id column first if none exists
CREATE INDEX CONCURRENTLY audit_events_event_time_idx ON app.audit_events (event_time);
```
Source: `references/schema-review.md` SCH-12.

**P5. Unused index on write-heavy `orders` (SCH-4).**
Location: `orders_payload_gin` (GIN on `payload`, about 10 MB), 0 scans since stats were last reset. Stats can reset on restart, so confirm over a longer window before dropping. Each index adds write, cache and vacuum work to every order insert.
Source: `references/schema-review.md` SCH-4, SCH-5.

## Operational

**O1. Scale to zero with a 10-minute timeout on production (SIZE-7, SIZE-8).**
Location: endpoint `primary`, `suspend_timeout_duration: 600s`; project default is also 600s.
Reason: any idle gap longer than 10 minutes wakes a compute with an empty cache, and session state and `pg_stat_statements` are cleared. The decision record gives a 24-hour default for production, or off when there is a latency target after idle.
Fix: set the suspend timeout to 24 hours (`86400s`), or turn scale to zero off if the billing service has a latency target.
Source: `references/placement-and-sizing.md` SIZE-7, SIZE-8, and "Decision: scale to zero"; `references/decisions.md` row "Scale to zero".

**O2. Billing role has no statement timeout and no idle-transaction timeout.**
Location: `pg_db_role_setting` for `app_billing`: only `idle_in_transaction_session_timeout = 0`. The reader and monitor roles have their own timeouts. The billing role has none for statements.
Fix:
```sql
ALTER ROLE app_billing SET idle_in_transaction_session_timeout = '60s';
ALTER ROLE app_billing SET statement_timeout = '30s';  -- starting point; tune to the slowest legitimate query
```
Source: `references/schema-review.md` SCH-7; `references/decisions.md` (timeouts follow connection decisions).

**O3. Autoscaling range is the test default and is not sized for production (SIZE-1, SIZE-3, SIZE-5, SIZE-12).**
Location: `autoscaling_limit_min_cu = 0.5`, `autoscaling_limit_max_cu = 2`.
Reason: the range is 1.5 CU wide, which passes SIZE-3, but the values were not chosen for this workload. The database here is 303 MB, so the test working set is small. The production working set and peak concurrency are not known.
Method: minimum CU = working set / (2 GB x 0.75), rounded up, then check the connection budget (SIZE-5). Maximum CU covers peak CPU and memory, and must stay at or below 32 so that scale to zero remains available (SIZE-7).
Cache hit rate and working-set size come from the Metrics tab, which I could not read. Read them weekly after go-live and adjust the minimum.
Connections: `SHOW max_connections` returned 450 in this session. I did not open `facts-compute-connections.md`, so I could not reconcile that with the SIZE-5 limit for this range. Check it before sizing the pool.
Source: `references/placement-and-sizing.md` SIZE-1, SIZE-3, SIZE-5, SIZE-12.

**O4. Password login is enabled on the project with no stated reason (CONN-31/32, DEC-1).**
Location: `enable_pg_native_login: true`. `app_billing` has a password set.
Reason: the decision record says password login is off by default on new projects and must be kept only for named tools that cannot rotate an hourly token. This project has no recorded reason.
Fix: disable password login unless a named client needs it. Move the billing service to OAuth tokens. Record the decision either way.
Source: `references/decisions.md` row "Password login" (CONN-31, CONN-32 rules were not loaded).

**O5. High availability is off, and no one has recorded a decision (HA-10).**
Location: `group: {min: 1, max: 1, enable_readable_secondaries: false}`. There is one primary and no secondaries.
Reason: the decision record requires an uptime target. Above 99.9% calls for HA. The billing service's target is not known.
Fix: state the uptime target. If it is above 99.9%, add HA; if not, record "HA off" with the reason.
Source: `references/decisions.md` rows "High availability" and "Readable secondaries".

**O6. Restore window is 7 days, undecided (REC-1, REC-2).**
Location: `history_retention_duration: 604800s` (7 days). No snapshot schedule was visible in the output I read.
Fix: choose the window from the recovery requirement (2 to 30 days) and record it. Add a snapshot schedule only if retention beyond the window is needed.
Source: `references/decisions.md` rows "Restore window" and "Snapshots".

**O7. Tables and the billing role are owned by a personal account.**
Location: every `app` table and the `app` schema are owned by `owner@example.com`. That account is also a member of `app_billing` and `databricks_superuser`.
Reason: a go-live database should not depend on one person's login. Owner-only maintenance (for example C2, P2) will stop if that person leaves or the account changes.
Fix: transfer ownership to a team or service owner role. Remove the personal account from `app_billing`.
Source: `references/decisions.md` (DEC-1, ownership is an operational decision); no specific rule loaded.

**O8. Audit logging is only partly configured.**
Location: `pgaudit.log = none` in this session. `pgaudit` is in `shared_preload_libraries`, and `audit_events` is the only audit table. The platform audit setup was not checked.
Fix: if billing audit is a compliance requirement, confirm what is audited at the platform level and whether `audit_events` is the system of record. Given C2, the app table alone is not sufficient evidence.

## Checked and acceptable

- Primary keys exist on `orders`, `customers`, `documents`, `job_queue`, `tenant_data` and `session_cache`.
- SSL is on. `password_encryption` is `scram-sha-256`.
- Autovacuum is on for all other tables, and they have run at least once.
- No application role is superuser. Only `app_billing` (BYPASSRLS, C2) and the owner have elevated attributes.
- Only one endpoint exists (read-write primary, no read replicas).
- `idle_in_transaction_session_timeout` defaults to 5 min at the server level; only the billing role overrides it (O2).

## Decision record (DEC-1)

| Decision | Current | Status | Action |
|---|---|---|---|
| High availability | Off (1 primary) | Undecided | Set uptime target (O5) |
| Readable secondaries | Off | Undecided | Follows HA decision |
| Production branch protection | Not protected | Wrong | Protect (C1) |
| Password login | On | Undecided, no reason | Likely off (O4) |
| Autoscaling range | 0.5 to 2 CU | Test default | Size for production (O3) |
| Scale to zero | On, 600 s | Wrong for production | 24 h or off (O1) |
| Pooled or direct connections | Not visible in project settings | Undecided | Record per client, check against connection limit (O3) |
| Restore window | 7 days | Undecided | Record reason (O6) |
| Snapshots | Not visible | Not checked | Decide with restore window (O6) |
| Cost attribution | Not visible | Not checked | Tags and budget policy (`references/security.md`, not loaded) |

## Open inputs needed before sizing or HA

1. Billing uptime target (above or below 99.9%)? This decides HA (O5).
2. Production working set in GB and peak concurrent connections or CU need. These set the autoscaling range (O3).
3. Does `session_cache` hold data that must survive a restart or suspend? (C3)

## Not verified

- Cache hit rate, working-set size, and the Metrics tab (not visible through the tools I had).
- `facts-versions-status.md`: I did not confirm that PostgreSQL 19 is the release status you want for go-live (SIZE-11).
- Security, connections and availability rule details beyond what the decision table states. Those files were not loaded, to stay within the skill's file budget.
- My SQL session sets `statement_timeout = 60s` and `default_transaction_read_only = on` through the wrapper. Those values are not server settings.

FILES_LOADED: <skill-dir>/SKILL.md, <skill-dir>/references/decisions.md, <skill-dir>/references/placement-and-sizing.md, <skill-dir>/references/schema-review.md
TOOL_CALLS: 7
