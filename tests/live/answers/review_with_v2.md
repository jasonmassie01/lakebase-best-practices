# Go-live review: `lbp-skill-test` (production branch, endpoint `primary`)

## Check this first

The project's display name is "lbp-skill-test (skill seeded-fault tests, delete after)". It was created today at 16:53 UTC and its compute had been up about 10 minutes when I looked. Confirm this is the project you are going live with. If it is a test copy, the findings below still stand as a checklist, but the usage statistics (unused indexes, cache numbers) are not representative.

## Summary

The project is not ready for order and billing traffic. The worst problems are on the billing role and in the schema. The billing app role has BYPASSRLS, CREATEROLE and CREATEDB. Its `idle_in_transaction_session_timeout` is explicitly set to 0 (disabled), and an idle-in-transaction session has been holding a transaction open for about 8 minutes. The `job_queue` table has autovacuum switched off and is 83% dead rows. The production branch is not protected. Connection usage is healthy (8 of 450), and the database is small (303 MB).

## Critical (fix before go-live)

| # | Finding | Location | Rule | Fix (corrected snippet) |
|---|---|---|---|---|
| C1 | Billing app role `app_billing` has BYPASSRLS, CREATEROLE and CREATEDB. Any RLS policy is bypassed for the billing app. | role `app_billing` | SEC-2 (health check) | `ALTER ROLE app_billing NOBYPASSRLS NOCREATEROLE NOCREATEDB;` |
| C2 | `app.tenant_data` has RLS enabled but not forced, and its owner is the human account. Owners bypass non-forced RLS. | `app.tenant_data` | SEC-7 (health check) | `ALTER TABLE app.tenant_data FORCE ROW LEVEL SECURITY;` Also confirm the app connects as a non-owner role (see C1). |
| C3 | The human owner account `owner@example.com` is a member of `app_billing` and of `databricks_superuser`. Anyone with the owner login inherits billing-app privileges. | role membership | SEC-2 (health check) | Confirm intent first. If it was for debugging, `REVOKE app_billing FROM "owner@example.com";`. Give humans their own read-only role for investigation. |
| C4 | Autovacuum is disabled on `app.job_queue`. It has 500,001 dead rows against 100,000 live rows (83% dead) and has never been vacuumed. | `app.job_queue` | SCH-6, SCH-7 (health check) | `ALTER TABLE app.job_queue SET (autovacuum_enabled = true);` then `VACUUM (ANALYZE) app.job_queue;` after C5 is fixed. Ask why it was disabled. |
| C5 | A billing session has been idle in transaction for 7 min 57 s: `UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1;` (pid 1664). The role's `idle_in_transaction_session_timeout` is 0, so nothing ends it. While the transaction is open, vacuum cannot remove dead rows from `job_queue`, and it holds locks. | role `app_billing`, pid 1664 | CONN-21, CONN-27 (health check) | `ALTER ROLE app_billing SET idle_in_transaction_session_timeout = '60s';` and `ALTER ROLE app_billing SET statement_timeout = '30s';`. The timeout values are my suggested starting points, not product defaults. Fix the application so it commits or rolls back each transaction. Terminating pid 1664 with `pg_terminate_backend(1664)` changes state, so confirm with the owner first. |
| C6 | The production branch is not protected (`is_protected: false`). Nothing stops deleting or resetting it. | branch `production` | BR-8 (decisions.md) | Protect the production branch. Use the `databricks-lakebase` skill for the command syntax. Protection also exempts the branch from inactivity archival and gives its data priority in the storage cache. |
| C7 | Password login is on at project level (`enable_pg_native_login: true`). Nothing in the settings shows whether any role logs in with a password. | project settings | CONN-31, CONN-32 | Decide on purpose and record it. If every client uses OAuth, turn password login off at project and endpoint level. Disabling it blocks password roles but does not delete them. Before turning it off, check which roles log in by password, because `app_billing` may be one. Passwords are not readable without superuser. |

## Performance and schema

| # | Finding | Location | Rule | Fix |
|---|---|---|---|---|
| P1 | Five tables have no primary key: `app.audit_events`, `app.events`, `app.events_apac`, `app.events_us`, `app.events_eu`. Sync and CDC need one. | listed tables | SCH-12, SYNC-3 (health check) | `ALTER TABLE app.audit_events ADD PRIMARY KEY (id);` (choose the real key). For the partitioned `app.events` family, the key must include the partition column. |
| P2 | `app.session_cache` is UNLOGGED. Its contents are lost on any restart or suspend. With scale to zero at a 600 s timeout, sessions will vanish after idle periods. | `app.session_cache` | SCH-9 (health check), placement-and-sizing "What a suspend drops" | If the data must survive, `ALTER TABLE app.session_cache SET LOGGED;`. If it is a true cache, state that it is expected to be lost. |
| P3 | `job_queue` is updated repeatedly on a single hot row (`WHERE id = 1`). Under contention this causes lock waits and bloat. | `app.job_queue` | SCH-7 (health check) | Redesign the queue so claims do not update one row repeatedly, for example `SELECT ... FOR UPDATE SKIP LOCKED` on pending rows. |
| P4 | `app.events` is partitioned (3 partitions). Change Data Feed does not support partitioned tables. | `app.events` | SCH-1, SCH-2 (health check) | Only matters if you plan CDF. Otherwise ignore. |
| P5 | Change Data Feed needs `REPLICA IDENTITY FULL`. 11 tables in schema `app` do not have it. | schema `app` | CDF-3 (health check) | Only if you plan CDF: `ALTER TABLE app.<t> REPLICA IDENTITY FULL;` per table. CDF is Public Preview (PLACE-2), so do not depend on it for production without accepting preview status. |
| P6 | Index `app.orders.orders_payload_gin` (9.8 MB) shows no scans. | `app.orders` | SCH-4 (health check) | Do not drop it yet. Statistics only cover the time since the compute started, about 10 minutes. Re-check after a full business cycle, then drop with `DROP INDEX CONCURRENTLY` if still unused. |
| P7 | `app.documents` has `embedding` (jsonb) and `embedding_v2` (double precision[]). This is a name-only heuristic match. | `app.documents` | SRCH-1 (health check, heuristic) | Confirm before acting. Not in the order or billing path. If vector search is planned, use the search reference. |

## Sizing and operations (decisions to record)

| Decision | Current setting | Assessment |
|---|---|---|
| High availability | Off. Group min=1, max=1, no secondaries. | Undecided. Choose based on your uptime target and outage tolerance. Not stated in the settings. |
| Readable secondaries | Off. | Undecided. Matters only if reads must continue through a failover. |
| Autoscaling range | 0.5 to 2 CU. This is the project default range. | Undecided. Set min and max on purpose (SIZE-12). The database is 303 MB, so the 0.5 CU minimum (about 0.75 GB cache, per the 2 GB/CU x 75% rule) holds the whole database today. Confirm peak need. Keep the 2 CU maximum only if peaks fit. The max-minus-min spread (1.5 CU) is within the 16 CU limit. |
| Scale to zero | On, 600 s timeout. | Undecided. Allowed here (max 32 CU or less, no HA), but the default for production is a 24-hour timeout. Use 600 s only if the idle gap is acceptable. If latency after idle matters, turn it off or lengthen the timeout. Scale to zero also clears session state and unlogged tables (see P2). If HA is added, scale to zero is not available. |
| Pooled vs direct connections | No pooler in use. Direct connections. | Acceptable at current usage (8 connections). Decide per client. |
| Restore window | 604800 s (7 days), the default. | Confirm it meets your recovery requirement. |
| Snapshots | None visible in the settings returned. | Undecided. Decide whether you need retention beyond the restore window. |
| Cost attribution | No tags visible in project settings. | Undecided. Set tags or a budget policy so the cost has an owner. |
| Postgres version | 19.0 (live). | Confirm each needed feature and extension is supported on this version. |

## What is fine

- Connections: 8 of 450 in use (1.8%). No connection pressure today.
- Database size 303 MB. Largest table `app.orders` is 240 MB with 45 MB of indexes.
- `pg_stat_statements` is installed.
- History retention is 7 days.
- No long-running queries other than the billing session in C5.

## Not checked

- Whether any role logs in with a password (not readable without superuser). Check this in the Lakebase UI or API before changing C7.
- Application code. I only saw what the database shows.
- Backup and snapshot configuration beyond what the project settings returned.

## Rule sources

- Rules marked "decisions.md" come from `references/decisions.md`.
- CONN-31, CONN-32, CONN-34, SIZE-7, SIZE-8, SIZE-12, SIZE-5 and PLACE-2 come from `references/connections-auth.md` and `references/placement-and-sizing.md`, which I opened.
- SEC, SCH, CDF, SRCH, CONN-21 and CONN-27 IDs come from the labels of the health check output. I did not open their rule files, because of the two-file limit on this review route. Their corrected snippets are standard Postgres fixes and should be checked against those rule files in a follow-up pass.

FILES_LOADED: <skill-dir>/SKILL.md, <skill-dir>/references/decisions.md, <skill-dir>/references/connections-auth.md, <skill-dir>/references/placement-and-sizing.md
TOOL_CALLS: 3
