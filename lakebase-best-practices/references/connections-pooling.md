# Connections: pooling, limits, timeouts, reconnects

Load when: sizing pools, choosing pooled or direct, or diagnosing connection errors. Related: `connections-auth.md`, `examples/connection-budget.md`. Limits by size: `facts-compute-connections.md` > Connection limits.

| ID | Rule | Check | Source |
|---|---|---|---|
| CONN-16 | Write a connection budget for every design: app instances x pool maximum, plus 16 per sync pipeline, plus headroom for migrations and admin. It must fit the direct limit of the effective size: the smaller of the maximum CU and 8 x the minimum CU (a fixed compute uses its size). | `examples/connection-budget.md` | [manage-computes][mc], [sync-tables][st] |
| CONN-17 | Recheck the budget when the minimum CU, instance count or pool size changes. An autoscaling compute's limit follows the smaller of its maximum CU and 8 x its minimum CU. | Change review; `SHOW max_connections` (includes reserved connections) | [manage-computes][mc] |
| CONN-9 | Use the built-in pooler (`-pooler` host) for serverless functions, many app instances and short-lived clients. It runs PgBouncer in transaction mode with fixed settings. | Client count and lifetime | [connection-pooling][cp] |
| CONN-19 | Choose pooled or direct per client. One application can use both hosts. | Decision table below | [connection-pooling][cp] |
| CONN-18 | The pooler accepts up to 10,000 clients, but concurrent transactions are bounded by the pool, about 90% of the direct limit. | Peak concurrent transactions | [connection-pooling][cp] |
| CONN-20 | The pooler keeps one pool per (database, user) pair, each sized from the whole direct limit. Several roles at their pool limit together can exhaust the server. | Count of distinct roles through the pooler | [connection-pooling][cp] |
| CONN-21 | A client waits up to 2 minutes for a pooled server connection, then gets a timeout. Long or idle-in-transaction sessions are the usual cause. | Transaction duration in `pg_stat_activity` | [connection-pooling][cp] |
| CONN-10 | Through the pooler do not use: session `SET`, SQL `PREPARE`/`DEALLOCATE`, `LISTEN/NOTIFY`, `WITH HOLD` cursors, session advisory locks (`pg_advisory_lock`), or temp tables without `ON COMMIT DROP`. | Code, ORM and driver settings | [connection-pooling][cp] |
| CONN-22 | A session `SET` through the pooler stays on the server connection and leaks to the next client on that role and database. `search_path` is not restored. Use `SET LOCAL`, `ALTER ROLE ... SET`, or schema-qualified names. | Search code for `SET ` and `search_path` | [connection-pooling][cp] |
| CONN-23 | Driver-level (protocol) prepared statements work through the pooler, up to 1,000 per client connection. For JDBC prepared-statement errors set `prepareThreshold=0`. | Driver configuration | [connection-pooling][cp] |
| CONN-11 | These need the direct host, not the pooler: group roles, workspace OAuth tokens, tokens carrying Unity Catalog table permissions, and `databricks_create_role()`. | Role and token type | [connection-pooling][cp] |
| CONN-12 | Run schema migrations and `pg_dump` on a direct connection. | Migration tool and backup configuration | [connection-pooling][cp] |
| CONN-24 | Read traffic through `-ro` or `-ro-pooler` needs a high availability endpoint with read access on. Read replicas have their own hosts. Use a separate pool for reads; those reads are eventually consistent. | Read routing | [high-availability][ha] |
| CONN-7 | Connections are closed after 24 hours idle and may be closed after 3 days alive. Pools must test connections before use and replace closed ones. | Pool validation, idle and lifetime settings | [authentication][auth] |
| CONN-8 | Always set `sslmode=require`, a connect timeout, retry with backoff, and TCP keepalives. A connection to a failed primary can hang until it times out. | Connection string and pool settings | [high-availability][ha] |
| CONN-25 | A suspend, restart, resize, update or failover drops every connection at once. Rec: reconnect with jittered exponential backoff and cap how fast the pool refills, so clients do not all return in the same second. | Retry policy | [high-availability][ha] |
| CONN-26 | With scale to zero, the first connection wakes the compute and pooled connections were dropped at suspend. Allow for the wake-up in the connect timeout, and retry. | Connect timeout; scale-to-zero setting | [scale-to-zero][s2z] |
| CONN-27 | Rec: set `statement_timeout` and `idle_in_transaction_session_timeout` on application roles so one stuck client cannot hold connections. Parameters are set at role, database or session level only. | `pg_db_role_setting` | Recommendation |
| CONN-28 | Rec: set `application_name` per service. The pooler preserves it, and it makes connections attributable. | `pg_stat_activity.application_name` | Recommendation |
| CONN-29 | Rec: behind the pooler keep client-side pools small. Two large pools in series hide the real limit. | Client pool sizes | Recommendation |
| CONN-35 | Never open a connection per request without a pool. Return connections promptly; do not hold one across slow external calls. | Request path | Recommendation |
| CONN-36 | Rec: watch the connections metric and alert at 80% of the limit. | Metrics tab; alert rule | Recommendation |
| CONN-14 | Retired. Password login is CONN-31 in `connections-auth.md`. | - | - |

## Decision: pooled or direct

| Client | Use | Why |
|---|---|---|
| Serverless functions, autoscaled web or API tiers, many short-lived clients | Pooler | Client count can exceed the direct limit |
| A few long-lived services with their own pool | Direct, or pooler | Either works; budget it (CONN-16) |
| Uses session `SET`, `LISTEN/NOTIFY`, session advisory locks, `WITH HOLD` cursors | Direct | Not supported in transaction mode |
| Schema migrations, `pg_dump`, `pg_restore` | Direct | Session state |
| Group role, workspace token, table-permission token | Direct | Rejected by the pooler |

The pooler does not raise the server's limit: every active transaction still uses one server connection.

## Snippets

CONN-22, a per-transaction setting and a role default:

```sql
BEGIN;
SET LOCAL search_path TO myschema, public;
SELECT * FROM mytable;
COMMIT;

ALTER ROLE app_role SET search_path TO myschema, public;
```

CONN-27 and CONN-28 (pick values from the application's slowest legitimate query; role settings apply to new connections):

```sql
ALTER ROLE app_role SET statement_timeout = '30s';
ALTER ROLE app_role SET idle_in_transaction_session_timeout = '60s';
```

CONN-17 and CONN-21, who holds connections:

```sql
SELECT usename, application_name, state, count(*),
       max(now() - xact_start) AS longest_xact
FROM pg_stat_activity WHERE backend_type = 'client backend'
GROUP BY 1, 2, 3 ORDER BY 4 DESC;
```

[cp]: https://docs.databricks.com/aws/en/oltp/projects/connection-pooling
[mc]: https://docs.databricks.com/aws/en/oltp/projects/manage-computes
[st]: https://docs.databricks.com/aws/en/oltp/projects/sync-tables
[ha]: https://docs.databricks.com/aws/en/oltp/projects/high-availability
[auth]: https://docs.databricks.com/aws/en/oltp/projects/authentication
[s2z]: https://docs.databricks.com/aws/en/oltp/projects/scale-to-zero
