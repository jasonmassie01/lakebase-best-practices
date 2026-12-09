# Lakebase best-practices skill: spec v4.1

Updated 2026-12-09. Product facts were checked against public Databricks documentation on 2026-12-08, and each traces to a page in section 12.

## 1. What changed

**v4.1 (this revision)**

- **Connections are now the lead topic.** They cause the most customer problems, so the single connections file became two (authentication, and pooling and limits), the rules grew from 15 to 35, and every design must include a connection budget. Four troubleshooting playbooks, a worksheet example and four evaluation tests were added, and all connection tests must pass to release.
- **Added a decision record** (section 5.6) from reviewer feedback: settings that must be chosen on purpose and written down, including HA, production branch protection, password login and the autoscaling range.
- **New rules from that feedback:** HA-10 (decide HA deliberately), BR-8 (protect the production branch), SIZE-12 (set the autoscaling range deliberately), CONN-31 (decide password login).

**v4, compared with v3**


- **Decision made: this is a standalone skill.** The plan to add best practices to the public `databricks-lakebase` skill was dropped to keep that skill's context small. This skill now owns that content. The options table from v3 is removed.
- **Context size is now a hard constraint** (section 3). The lesson from the dropped plan applies here too: a skill that loads too much gets cut.
- **Files are smaller and more numerous.** v3 had 12 reference files of 110 to 250 lines. v4 has 16 reference files capped at 150 lines, plus per-language examples and two scripts that cost no context until they run.
- **Every module now has a rule catalog** (section 6): 160 rules and 14 troubleshooting playbooks, all with IDs, so a review can cite `CONN-3` and a test can check for it.
- **Added:** a question protocol, bundled scripts, a trigger test set, and context metrics in the evaluation plan.
- **Moved:** the corrections to v2 are now Appendix A.

## 2. Scope

- **Audience:** Databricks customers on AWS and Azure: architects, application developers, data and ML engineers, platform teams. GCP is out of scope until its feature status is checked (section 11).
- **Purpose:** make an AI agent give correct, sourced judgment about Lakebase Postgres (Autoscaling) in four modes: design, review, implement, troubleshoot.
- **Relationship to `databricks-lakebase`:** that skill is the command reference: which CLI and SDK calls to run. This skill is the judgment: what to choose, what to flag, how to diagnose. This skill does not restate command syntax. When it needs a command, it names the operation and defers.
- **Non-goals:**
  - Command reference.
  - Price quotes. Link to the public pricing page.
  - Roadmap or unreleased features.
  - Legacy Provisioned instances, beyond a pointer to the upgrade page.
  - General Postgres tutoring unrelated to Lakebase.

## 3. Context budget (new)

The skill is judged on what it adds per token loaded. These limits are requirements, and the evaluation plan measures them.

| Item | Limit | Why |
|---|---|---|
| Frontmatter description | 60 words | It is in context for every conversation, whether or not the skill triggers. |
| `SKILL.md` body | 90 lines, about 1,200 tokens | Loaded on every trigger. |
| Any reference file | 150 lines, about 2,000 tokens | One topic per file, so a request loads one. Connections are split in two for this reason. |
| Any example file | 80 lines | One language or tool per file. |
| Typical request | `SKILL.md` + 1 reference + at most 1 example, under 4,000 tokens | Target for 80% of evaluation prompts. |
| Worst case | `SKILL.md` + 3 references, under 8,000 tokens | Cross-cutting design questions. |

How the skill stays inside them:

1. **Rules, not prose.** Reference files are rule tables: ID, rule, how to check, source. No introductions, no restating what Postgres is.
2. **One language per example file.** A Java user never loads the Python pool example.
3. **Scripts instead of instructions.** Diagnostics ship as a SQL script the agent runs. Its text never enters context; only its output does.
4. **Numbers in one place.** Limits and versions live in `facts.md`. Other files point to it, so a number is never loaded twice.
5. **No duplicated how-to.** Command syntax stays in `databricks-lakebase`.
6. **Load on demand, and say so.** `SKILL.md` instructs: load one reference file, answer, and load a second only if the first says to.

## 4. Design principles

1. **Public sources only.** Every product fact traces to a public Databricks page. Advice that is not in the docs is marked "Recommendation" in the rule catalog and is never stated as product behavior.
2. **Verify live before relying on a number.** When a decision depends on a volatile fact, check the running system (`SHOW max_connections`, `SHOW shared_buffers`, `SELECT version()`, the endpoint's settings) or the release notes. The public docs disagree with themselves on at least one number, so the live value wins.
3. **State release status and cloud.** Any recommendation that depends on a Beta or Preview feature says so and names the clouds. Never recommend one for production without that flag.
4. **Confirm before destructive actions.** Deleting a project, branch or synced table, resetting a branch, and dropping objects all need explicit confirmation.
5. **Honest fit.** Placement is between Lakebase and Delta Lake, and the skill does not recommend other databases. When a requirement is not met, it says so plainly and offers the closest on-platform alternative.
6. **Ask little.** The skill asks only for inputs that change the answer (section 5.3), and proceeds on stated assumptions otherwise.

## 5. SKILL.md

### 5.1 Frontmatter

```
---
name: lakebase-best-practices
description: Design, size, review and troubleshoot Databricks Lakebase Postgres. Use for Lakebase vs Delta Lake placement, compute sizing, high availability, schema or query review, connection pooling and OAuth, sync with Unity Catalog, Terraform or bundle review, Postgres migration, and diagnosing slow queries, connection errors, sync failures or cost. For command syntax use databricks-lakebase.
metadata:
  version: "0.1.0"
  facts_verified: "2026-12-08"
---
```

The description is 52 words.

### 5.2 Body (90 lines)

1. **Six invariants**, one line each:
   - Lakebase for low-latency reads and writes and mutable state; Delta Lake for scans and history; both, bridged by sync, when needed.
   - Size for the working set, not total data. A cache miss is a network read.
   - It is managed Postgres: no superuser, no host access, parameters at session, database or role level only.
   - Session state and unlogged tables do not survive a restart or suspend.
   - Check `facts.md` or the live system for any version, limit or status.
   - Connections are the most common failure. Every design states its connection plan and budget.
2. **The six principles** from section 4, one line each.
3. **Router table** (section 5.4).
4. **Output contracts** (section 5.5), four short templates.
5. **Loading rule:** load one reference file, answer, and load another only if a rule there points to it.

### 5.3 Question protocol (new)

Ask only when the answer changes the recommendation and the user has not said. At most three questions in one turn.

| Input | Changes | Default if unknown |
|---|---|---|
| Cloud and region | Feature availability, release status | State the assumption; flag cloud-specific features |
| Postgres version | Extension and feature support | Check live, else assume the current default |
| Hot data size and peak concurrency | Compute range, connections | Give the sizing method, not a number |
| Uptime and read-continuity need | HA and secondary count | Single compute for non-production |
| Freshness target for synced data | Sync mode | Snapshot or Triggered |
| Regulated data | Compliance profile, audit | Ask; do not assume |

### 5.4 Router

| User intent | Load |
|---|---|
| Lakebase or Delta? How big? | `placement-and-sizing.md` |
| Uptime, failover, replicas, backups | `availability-and-recovery.md` |
| Review DDL, queries, indexes, vacuum | `schema-review.md` |
| Vector or text search | `search.md` |
| Unity Catalog data into Lakebase | `sync-into-lakebase.md` |
| Lakebase data into Delta, or lakehouse queries | `sync-out-of-lakebase.md` |
| Tokens, roles to connect as, login failures | `connections-auth.md`, then one `examples/pool-*.md` |
| Pooling, connection limits, timeouts, reconnects | `connections-pooling.md`, then `examples/connection-budget.md` if sizing |
| Roles, row-level security, networking, audit | `security.md` |
| Terraform | `terraform.md` |
| Bundles, CLI or SDK automation | `bundles-and-cli.md` |
| Branches, CI/CD, schema migrations | `branching-and-cicd.md` |
| Slow, failing or erroring | `troubleshooting.md`; run `scripts/health_check.sql` |
| Unexpected cost | `cost.md` |
| Bring a Postgres database in | `migration.md` |
| Data API | `data-api.md` |
| Any version, limit or status | `facts.md` |

### 5.5 Output contracts

1. **Design.** In this order:
   - A placement table: entity, engine, sync mechanism, freshness target.
   - A topology summary: project and branch layout, compute range, HA and replica counts, auth method, automation tool.
   - The connection plan: pooled or direct per client, and the connection budget (CONN-16).
   - The decision record (section 5.6).
   - Assumptions, and every Beta or Preview dependency with its cloud.
2. **Review.** Findings ranked Critical, Performance, Operational. Each has the rule ID, the location, the reason, a corrected snippet and the source. If nothing is wrong, say so in one line. A production setting from the decision record with no stated reason is an Operational finding (DEC-1).
3. **Implement.** Complete, runnable artifacts in the user's language and tool, with minimum versions. Syntax follows `databricks-lakebase`.
4. **Troubleshoot.** The symptom restated, the checks run and what each showed, the cause, the fix, and how to confirm the fix worked.

### 5.6 Decision record (new)

Some settings have defaults that are wrong for many production systems, and nobody notices until an incident. The skill does not prescribe one answer for these. It requires that each is decided on purpose and written down with a reason. A production design or configuration that leaves one undecided is an Operational finding (DEC-1).

| Decision | Options | What decides it | Rules |
|---|---|---|---|
| High availability | Off, or 1 to 3 secondaries | Uptime target above 99.9%, tolerance for an outage while a compute is replaced, cost of extra always-on computes | HA-10, HA-1 to HA-9 |
| Readable secondaries | Off, or on with two or more | Whether reads must continue through a failover | HA-4, HA-5 |
| Production branch protection | Protected or not | Almost always protected. One protected branch per project. | BR-8 |
| Password login | Off, or on for named tools | Whether any client cannot rotate a token hourly | CONN-31 |
| Autoscaling range | Minimum and maximum CU | Working set, connection budget, peak load, the 16 CU spread | SIZE-12, SIZE-1 to SIZE-5 |
| Scale to zero | On with a timeout, or off | Latency target after idle; not available with HA or above 32 CU | SIZE-7, SIZE-8 |
| Pooled or direct connections | Per client | Client count and lifetime, session features in use | CONN-19 |
| Restore window | 2 to 30 days | Recovery requirement against storage cost | REC-1, COST-5 |
| Snapshots | None, or a schedule | Retention beyond the restore window | REC-2 |
| Cost attribution | Tags and budget policy | Who pays | SEC-13 |

In a design, the record is a table with the choice and a one-line reason for each row. In a review, the skill reads the current settings and asks for the reason where none is evident.

## 6. Rule catalog

Each reference file is a table of these rules with one more column: the source link. "Rec" marks a recommendation that is not documented product behavior. Numbers shown here are for review; in the built skill they live in `facts.md`.

### 6.1 `placement-and-sizing.md`

| ID | Rule | Check |
|---|---|---|
| PLACE-1 | Point lookups, short transactions and mutable app or agent state go in Lakebase. Scans, aggregates, history and training data go in Delta. | Query shapes per entity |
| PLACE-2 | When one entity needs both, keep the hot window in Lakebase and sync or age the rest to Delta. | Retention need versus access pattern |
| PLACE-3 | Region is fixed to the workspace region. Confirm Lakebase is available there before designing. | `facts.md` region list |
| SIZE-1 | Estimate the working set (hot rows and their indexes) and choose a minimum CU whose compute cache holds it. The cache is up to 75% of RAM at about 2 GB per CU. | Working-set and cache-size metrics |
| SIZE-2 | Target a cache hit rate of 99% or better for OLTP. Below that, raise the minimum CU before adding indexes. | Cache hit rate metric |
| SIZE-3 | Maximum minus minimum is at most 16 CU. | Proposed range |
| SIZE-4 | Above 64 CU, computes are fixed-size. Fixed sizes go to 112 CU. | Peak need |
| SIZE-5 | The connection limit of an autoscaling compute follows the smaller of its maximum CU and 8 times its minimum CU. A low minimum caps connections. | `SHOW max_connections` |
| SIZE-6 | Budget connections: app pools across all instances, plus up to 16 per sync pipeline, plus admin headroom. | Sum against the limit |
| SIZE-7 | Scale to zero needs a maximum of 32 CU or less and no HA. It is on by default for the production branch with a 24-hour timeout. | Endpoint settings |
| SIZE-8 | For latency-sensitive production, turn scale to zero off or lengthen the timeout. A wake-up starts with an empty cache. | Latency target |
| SIZE-9 | Rec: keep each request to few round trips. Batch statements, use set-based SQL, keep transactions short. | Statements per request |
| SIZE-10 | Rec: strict tenant isolation means separate projects. Many tenants in one project share compute, connections and vacuum capacity. | Tenancy requirement |
| SIZE-11 | Choose the Postgres version after checking each needed feature and extension against it. There is no in-place major upgrade. | `facts.md` version table |
| SIZE-12 | Set the minimum and maximum CU on purpose and record why. Do not keep the range the project was created with. | Endpoint range against SIZE-1 to SIZE-6 |

### 6.2 `availability-and-recovery.md`

| ID | Rule | Check |
|---|---|---|
| HA-1 | HA is one primary and one to three secondaries in other availability zones. `group` min and max are the total compute count and must be equal. | Endpoint `group` |
| HA-2 | HA requires scale to zero off. All computes share one autoscaling range, and secondaries are never smaller than the primary. | Endpoint settings |
| HA-3 | HA is per endpoint. Set it at project creation with `initial_endpoint_spec`. New branches do not inherit it. | Each production endpoint |
| HA-4 | Secondaries serve reads only when read access is enabled, through the `-ro` hostname. | `enable_readable_secondaries` |
| HA-5 | With readable secondaries, use two or more. With one, reads stop during failover until a replacement is ready. | Secondary count |
| HA-6 | Size each secondary to carry the full read load alone. | Read load versus one compute |
| HA-7 | Reads on secondaries and replicas are eventually consistent. Keep read-your-writes paths on the primary. | Code paths using `-ro` |
| HA-8 | Failover terminates connections. Every client needs retry with backoff, TCP keepalives and a connect timeout. | Client configuration |
| HA-9 | The SLA is 99.99% for HA endpoints and 99.9% for single compute. Connection strings to secondaries are excluded. | Stated uptime target |
| HA-10 | Decide HA on purpose for each production endpoint, and record the reason either way. Not every application needs it. It adds one to three always-on computes and removes scale to zero. | Decision record |
| REPL-1 | Read replicas are separate endpoints for read scaling, up to 6 per branch. They are not promoted on failover. | Purpose of each replica |
| REPL-2 | Replicas count toward the limit of concurrently active computes per project. | Compute count |
| REPL-3 | After resizing the primary, restart its replicas so their settings match. | Change procedure |
| REPL-4 | Rec: a new replica starts with a cold cache. Warm it with representative queries before routing traffic. | Rollout plan |
| REC-1 | Point-in-time restore covers a window of 2 to 30 days, default 7. A restore creates a new branch. | Restore window |
| REC-2 | Snapshots are for retention beyond the restore window. Root branches only; manual snapshots are capped per project. | Retention requirement |
| REC-3 | A deleted project is recoverable for 7 days, and its ID is reserved for that time. | Deletion procedure |
| REC-4 | Cross-region disaster recovery is not generally available and failover is manual. Do not design on it without confirmed access. | DR requirement |
| REC-5 | Planned updates restart the compute for a few seconds. Choose the update window, and rely on HA-8 to ride through it. | Update window |
| REC-6 | Rec: test a restore and a failover-style reconnect before go-live. | Runbook |

### 6.3 `schema-review.md`

| ID | Rule | Check |
|---|---|---|
| SCH-1 | Do not carry Delta-style low-cardinality partitioning into Postgres. Use range partitions for retention of a hot window only. | Partition keys |
| SCH-2 | Partitioned tables cannot participate in Change Data Feed. | Tables in a CDF schema |
| SCH-3 | Every lookup predicate has a supporting index. Confirm with `EXPLAIN (ANALYZE, BUFFERS)`. | Plans for top queries |
| SCH-4 | Prefer narrow composite and covering indexes. Drop unused indexes on write-heavy tables. | `pg_stat_user_indexes` |
| SCH-5 | Promote filtered JSONB keys to typed columns. Move large payloads out of frequently updated rows. | JSONB predicates, row width |
| SCH-6 | Tune autovacuum per table on high-churn tables. Instance-level settings are not available. | Table storage parameters |
| SCH-7 | Long-running and idle-in-transaction sessions block cleanup and grow storage. Set timeouts and find the offenders. | `pg_stat_activity` |
| SCH-8 | Rec: do not use `VACUUM FULL` as routine maintenance; it takes an exclusive lock. Rebuild indexes with `REINDEX CONCURRENTLY`. | Maintenance jobs |
| SCH-9 | Unlogged and temporary tables are lost on restart or suspend, and temp space on local disk is limited. | `relpersistence` |
| SCH-10 | Check each extension against the supported list for the project's Postgres version. Some common ones are not offered. | `facts.md`, extensions page |
| SCH-11 | Per-table settings and owner-only commands cannot be applied to synced tables. | Table owner |
| SCH-12 | Every table has a primary key. Sync and Change Data Feed depend on it. | Tables without one |

### 6.4 `search.md`

| ID | Rule | Check |
|---|---|---|
| SRCH-1 | Store embeddings in `vector` or `halfvec` columns, not JSONB or arrays. | Column types |
| SRCH-2 | For synced tables, install the extension first, then map array columns with `type_overrides`. | Sync definition |
| SRCH-3 | Lakebase Search adds `lakebase_vector` indexes and `lakebase_text` BM25 search alongside pgvector. Confirm status for the cloud. | `facts.md` |
| SRCH-4 | Rec: measure recall, latency and build time on your own data before choosing an index type. Do not quote generic numbers. | Test results |
| SRCH-5 | Rec: test filtered queries and result ordering on Lakebase index types; do not assume every pgvector setting applies. | Query tests |
| SRCH-6 | An index build on a large table needs memory and time. Schedule it, and for synced tables see SYNC-9. | Build plan |
| SRCH-7 | For hybrid search, combine vector and text results in SQL and rank in one query. | Query shape |

### 6.5 `sync-into-lakebase.md`

| ID | Rule | Check |
|---|---|---|
| SYNC-1 | Choose the mode by freshness. Snapshot copies everything. Triggered and Continuous are incremental and need a change data feed on the source. | Freshness target |
| SYNC-2 | When more than about 10% of the source changes between runs, Snapshot is more efficient. | Change rate |
| SYNC-3 | The primary key is required, must be unique and cannot change. Rows with a null key are dropped. Use a timeseries key for repeats. | Source key quality |
| SYNC-4 | Treat synced tables as read-only. Supported operations are reads, `CREATE INDEX` and `DROP TABLE`. Direct writes are overwritten. | Application writes |
| SYNC-5 | Only additive schema changes survive Triggered and Continuous. Anything else means delete and recreate. | Planned source changes |
| SYNC-6 | A full refresh holds two copies until it finishes. Plan storage for it. | Table size versus quota |
| SYNC-7 | Deleting the synced table in Unity Catalog drops the Postgres table. | Before any delete |
| SYNC-8 | Each pipeline uses up to 16 connections. See SIZE-6. | Pipeline count |
| SYNC-9 | `CREATE INDEX` blocks sync writes, and `CONCURRENTLY` is not supported on synced tables. A build over 20 minutes fails a waiting sync. Build outside sync windows. | Index plan |
| SYNC-10 | Source names should be lowercase letters, digits and underscores. Null bytes in strings break the sync. | Source data |
| SYNC-11 | LTAP Direct Writes speeds up initial loads and Snapshot syncs. It is opt-in at creation and cannot be added later. Check cloud status and Postgres version. | `facts.md` |
| SYNC-12 | Grant application roles access to a synced table after it is online. | Role grants |
| SYNC-13 | For streaming writes, use the Lakebase and PostgreSQL sink. Upsert by key; merge strategies need a newer runtime. | Runtime version |
| SYNC-14 | Do not assume the streaming sink propagates deletes; it is not documented. | Delete requirement |
| SYNC-15 | Rec: delete sync pipelines and online stores that are no longer used; they keep costing. | Inventory |

### 6.6 `sync-out-of-lakebase.md`

| ID | Rule | Check |
|---|---|---|
| CDF-1 | Change Data Feed is the supported path from Lakebase to Delta. It is in Public Preview. | `facts.md` status |
| CDF-2 | It is configured per schema and includes every current and future table in it. | Schema layout |
| CDF-3 | Each table needs `REPLICA IDENTITY FULL`. Add an event trigger so new tables get it. | `pg_class.relreplident` |
| CDF-4 | A schema change triggers a full re-snapshot of that table. | Migration plan |
| CDF-5 | Destination restrictions: no row filters or column masks, no Delta change data feed on the destination, and some storage configurations are unsupported. | Destination catalog |
| CDF-6 | History tables record change type, LSN, transaction ID and timestamp. Build current-state tables downstream. | Consumer design |
| UC-1 | Registering a database in Unity Catalog gives a read-only catalog, queried from serverless compute only. | Compute type |
| UC-2 | Those queries run on Lakebase compute and compete with the application. Keep heavy analytics on Delta. | Query load |
| UC-3 | Unity Catalog privileges govern the catalog path. Postgres grants govern direct connections. They are independent. | Both sets of grants |
| UC-4 | A project is operated from its own workspace, and source catalogs must be accessible there. | Workspace bindings |
| UC-5 | Lakebase can publish or subscribe with logical replication, over public networking only. It copies data, not schema. | Network path |

### 6.7 Connections: `connections-auth.md` and `connections-pooling.md`

Connections cause more customer problems than any other area, so this topic has the most rules and the strictest tests. The failures fall into four groups: tokens that expire, limits that are hit, session features that break behind the pooler, and clients that do not reconnect.

**`connections-auth.md`: who connects, and with what**

| ID | Rule | Check |
|---|---|---|
| CONN-1 | Prefer OAuth. Order: Databricks Apps binding, service principal with the SDK, REST token exchange, native passwords for tools that cannot rotate. | Auth method |
| CONN-2 | The database token lasts at most 60 minutes and is checked only at login. Open connections stay open after it expires. | Token source |
| CONN-3 | Fetch a fresh token for each new physical connection. Never fetch once at startup. | Pool code |
| CONN-4 | Recycle pooled connections at 45 minutes, so a reconnect never uses an expired token. | Pool max lifetime |
| CONN-5 | Use the credential API token, not the workspace OAuth token, as the Postgres password. | Token call |
| CONN-6 | The service principal needs the "Workspace access" entitlement, or credential generation fails. | SP entitlements |
| CONN-13 | Copy hostnames from the Connect dialog or the endpoint status. Do not construct them. | Host source |
| CONN-15 | Databricks Apps inject host, user and database, not a password. The app mints its own token. | App code |
| CONN-30 | A token reaches every project and database the identity has access to in the workspace. Use one service principal per application and grant it only what it needs. | SP permissions |
| CONN-31 | Decide password login on purpose. It is off by default on new projects, but existing projects keep their earlier setting. There is a project toggle and a per-endpoint toggle. | Both toggles |
| CONN-32 | If passwords are on: one role per tool, least privilege, stored in a secret manager, rotated on a schedule. They do not expire on their own. | Password roles |
| CONN-33 | Rec: for local development, mint a token per session with the CLI. Do not paste tokens into config files or commit them. | Repository scan |
| CONN-34 | The role a client connects as must exist in that branch and database, with grants. A role on production is not on older branches. | `pg_roles` on the target |

**`connections-pooling.md`: limits, pooling, timeouts, reconnects**

| ID | Rule | Check |
|---|---|---|
| CONN-16 | Write a connection budget for every design. Add app instances times pool maximum, 16 per sync pipeline, and headroom for migrations and admin. The total must fit the limit at the minimum compute size. | `examples/connection-budget.md` |
| CONN-17 | Recheck the budget whenever the minimum CU, instance count or pool size changes. The limit follows the minimum (SIZE-5). | Change review |
| CONN-9 | Use the built-in pooler (the `-pooler` hostname) for serverless functions, many app instances and short-lived clients. It runs in transaction mode. | Client count and lifetime |
| CONN-19 | Choose pooled or direct per client. Direct suits a few long-lived connections, session features, migrations and `pg_dump`. One application can use both hostnames. | Per-client choice |
| CONN-18 | The pooler accepts up to 10,000 clients, but concurrent transactions are bounded by the pool, about 90% of the direct limit. | Peak concurrent transactions |
| CONN-20 | The pooler keeps a separate pool for each database and user pair. Several roles each running at their pool limit can exhaust the server. | Distinct roles through the pooler |
| CONN-21 | A client waits up to 2 minutes for a pooled server connection, then gets a timeout. Long transactions are the usual cause. | Transaction duration |
| CONN-10 | Through the pooler, do not use session `SET`, SQL `PREPARE`, `LISTEN/NOTIFY`, `WITH HOLD` cursors, session advisory locks, or temp tables without `ON COMMIT DROP`. | Code and ORM settings |
| CONN-22 | A session `SET` through the pooler leaks to other clients on that role. Use `SET LOCAL` inside a transaction, `ALTER ROLE ... SET` for defaults, or schema-qualified names. | `search_path` usage |
| CONN-23 | Protocol-level prepared statements work through the pooler, up to 1,000 per client connection. Check the driver's prepared-statement settings. | Driver configuration |
| CONN-11 | Group roles, workspace tokens and tokens carrying table permissions need a direct connection, not the pooler. | Role and token type |
| CONN-12 | Run schema migrations and `pg_dump` on a direct connection. | Tool configuration |
| CONN-24 | Read traffic through `-ro` or `-ro-pooler` needs an HA endpoint with read access on. Read replicas have their own hostnames. Use a separate pool for reads. | Read routing |
| CONN-7 | Connections may be closed after 24 hours idle or 3 days alive. Pools must test connections before use and replace closed ones. | Pool validation settings |
| CONN-8 | Always `sslmode=require`, a connect timeout, retry with backoff, and TCP keepalives. | Connection string and pool |
| CONN-25 | A suspend, restart, resize or failover drops every connection at once. Reconnect with jittered backoff so clients do not all return in the same second. | Retry policy |
| CONN-26 | With scale to zero, the first connection wakes the compute. Set the connect timeout to allow for it, and retry. | Connect timeout |
| CONN-27 | Rec: set `statement_timeout` and `idle_in_transaction_session_timeout` on application roles, so one stuck client cannot hold connections. | Role settings |
| CONN-28 | Rec: set `application_name` per service. The pooler preserves it, and it makes connections attributable. | `pg_stat_activity` |
| CONN-29 | Rec: when using the pooler, keep client-side pools small. Two large pools in series hide the real limit. | Pool sizes |
| CONN-35 | Never open a connection per request without a pool. Return connections promptly; do not hold one across slow external calls. | Request path |
| CONN-36 | Rec: watch the connections metric and alert at 80% of the limit. | Alerting |
| CONN-14 | Password login is covered by CONN-31. This ID is kept for reference. | Retired |

### 6.8 `security.md`

| ID | Rule | Check |
|---|---|---|
| SEC-1 | Project permissions and Postgres grants are separate and do not sync. Removing one does not remove the other. | Both, on offboarding |
| SEC-2 | Applications connect as a dedicated least-privilege role, never the project owner or `databricks_superuser`. | Connection user |
| SEC-3 | Rec: use one identity for schema migrations and another for the running application. | Role design |
| SEC-4 | `databricks_create_role()` creates a login-only role. Grants are a separate step, per database. | Role grants |
| SEC-5 | Role state is per branch. A new role on production does not appear on existing branches. | Branch roles |
| SEC-6 | Group membership is checked only at login. | Access-revocation procedure |
| SEC-7 | Row-level security does not bind table owners or roles with BYPASSRLS. Test as the application role, and force it for owners where needed. | Policy tests |
| SEC-8 | Views run as their owner unless `security_invoker` is set. | Views over protected tables |
| SEC-9 | Through a registered Unity Catalog catalog, queries arrive as a shared role, so per-user policies do not apply on that path. | Access paths |
| SEC-10 | If the workspace uses Private Link, Lakebase needs inbound private connectivity too. Check status for the cloud. | Network design |
| SEC-11 | Telemetry tables are not an audit log. Managed audit logging requires the compliance security profile. | Audit requirement |
| SEC-12 | For regulated data, confirm the compliance profile and that each feature in use is permitted under it. | Data classification |
| SEC-13 | Tag projects and set a budget policy for attribution. | Project spec |

### 6.9 `terraform.md`

| ID | Rule | Check |
|---|---|---|
| TF-1 | Pin the provider to the release that made the Lakebase resources GA, or later. Check per-resource status. | Provider constraint |
| TF-2 | Never leave `spec` null. | Resource blocks |
| TF-3 | Adopt the automatically created production branch, primary endpoint, default database and roles with `replace_existing = true`. | Those four resources |
| TF-4 | Protect production: `is_protected` on the branch and `prevent_destroy` in the lifecycle block. | Production branch |
| TF-5 | Use a fixed `expire_time` for branches. `ttl` is recalculated on every apply. | Branch expiry |
| TF-6 | Removing a managed database or role from config deletes the real object. Use `terraform state rm` to stop managing it. | Planned removals |
| TF-7 | `membership_roles` is a full replacement. Omitting it can clear memberships. | Role blocks |
| TF-8 | Set HA at creation with `initial_endpoint_spec`, or on the endpoint with `group` and `no_suspension`. | Endpoint blocks |
| TF-9 | Read computed values from `status` with `try()`. | Data source usage |
| TF-10 | Teardown of a protected branch is two steps: unprotect and apply, then destroy. | Destroy procedure |
| TF-11 | Use shared remote state when more than one person or pipeline applies. | Backend |

### 6.10 `bundles-and-cli.md`

| ID | Rule | Check |
|---|---|---|
| DAB-1 | Bundle support for Lakebase resources is Beta. Say so when recommending it. | `facts.md` |
| DAB-2 | Use `postgres_projects` and related keys for new work. Legacy `database_instances` still works but is not the path forward. | Resource keys |
| DAB-3 | Check the CLI version gate for each resource key. | `databricks version` |
| DAB-4 | `bundle destroy` soft-deletes. A purge is a separate CLI call. | Teardown script |
| DAB-5 | Bind an app to a database with the full resource name, not the Postgres database name. | App resource block |
| CLI-1 | Create, update and delete are long-running operations. Wait for them, or poll when using `--no-wait`. | Scripts |
| CLI-2 | Updates need an update mask naming each changed field. | Update calls |
| CLI-3 | `create-branch` requires an expiry choice: a TTL or no expiry. | Branch scripts |

### 6.11 `branching-and-cicd.md`

| ID | Rule | Check |
|---|---|---|
| BR-1 | Branches are copy-on-write and instant. Use them for tests, previews and risky changes. | Environment plan |
| BR-2 | Give every non-production branch an expiry. Expiring branches bill for changed data only; permanent ones bill for full size. | Branch list |
| BR-3 | Maximum expiry is 30 days. Protected and default branches cannot expire. | TTL values |
| BR-4 | There is no merge. Promotion means running the same migration on the parent. | Release process |
| BR-5 | Reset overwrites a branch from its parent and is blocked when it has children. | Before reset |
| BR-6 | One protected branch per project. | Protection plan |
| BR-7 | Branch data is production data. Rec: restrict access, or mask sensitive columns on the branch before sharing it. | Access to branches |
| BR-8 | Protect the production branch. It then cannot be deleted or reset, the project cannot be deleted, it is not archived for inactivity, and its data is prioritized in the storage cache. | Branch protection |
| BR-9 | Branches created from a protected branch get new role passwords, so password clients must be given the new ones. | Password roles on child branches |
| CI-1 | Rec: one expiring branch per pull request, on a small compute that scales to zero. | Pipeline |
| CI-2 | Rec: the pipeline checks the branch has an endpoint and creates one if not. Docs are inconsistent on whether it is automatic. | Pipeline step |
| CI-3 | Rec: migrations are versioned, idempotent and run by one tool, on a direct connection (CONN-12). | Migration setup |
| CI-4 | Rec: use expand-and-contract for changes that would break the running version. | Migration content |
| CI-5 | Rec: name branches by purpose, and set expiry by purpose: hours for CI, days for development. | Naming and TTL |

### 6.12 `troubleshooting.md`

Run `scripts/health_check.sql` first. Then follow the matching row.

| ID | Symptom | Checks, in order | Likely cause and fix |
|---|---|---|---|
| TS-1 | Slow after idle or restart | Was the compute suspended? Cache hit rate. Minimum CU against working set. | Cold cache: SIZE-1, SIZE-8 |
| TS-2 | Slow in steady state | Plans, missing index, cache hit rate, round trips per request | SCH-3, SIZE-2, SIZE-9 |
| TS-3 | "Too many connections" | `SHOW max_connections`, connections by role and application, minimum CU, pooler in use, sync pipelines, pool sizes times instances | CONN-16, CONN-17, SIZE-5, CONN-9 |
| TS-4 | Login fails after about an hour | Where the token is fetched, pool lifetime | CONN-3, CONN-4 |
| TS-5 | "Not supported with pooled connections" | Role type, token type | CONN-11 |
| TS-6 | Credential generation fails for a service principal | Entitlements | CONN-6 |
| TS-7 | Errors only through the pooler | Session features in code or ORM | CONN-10 |
| TS-8 | Synced table stuck or failing | Key duplicates or nulls, source change feed, index build, schema change, null bytes | SYNC-3, SYNC-5, SYNC-9, SYNC-10 |
| TS-9 | Change Data Feed missing a table | Replica identity, partitioning, empty table | CDF-3, SCH-2 |
| TS-10 | Storage growing faster than data | Long transactions, restore window, branches, snapshots, refresh in progress | SCH-7, COST-4 to COST-6, SYNC-6 |
| TS-11 | Stale reads on a replica or `-ro` | Replication delay metric | HA-7 |
| TS-12 | Errors during failover or an update | Retry, keepalive and timeout settings | HA-8 |
| TS-15 | Pooled clients time out after about 2 minutes | Long or idle-in-transaction sessions, peak concurrent transactions against the pool, roles sharing the server | CONN-18, CONN-20, CONN-21, CONN-27 |
| TS-16 | First request after idle fails or is slow | Scale-to-zero setting, connect timeout, retry, closed idle connections | CONN-7, CONN-26, SIZE-8 |
| TS-17 | Wrong schema or another client's settings through the pooler | Session `SET` in code, ORM or migration tool | CONN-22 |
| TS-18 | Works locally, fails when deployed | Which token is used, entitlement, role exists on that branch, pooled versus direct hostname | CONN-5, CONN-6, CONN-11, CONN-34 |
| TS-19 | Every client errors at once, then recovers slowly | Recent suspend, resize, update or failover; retry policy without jitter | CONN-25, HA-8 |
| TS-13 | Row-level security not filtering | Connecting role, table owner, view ownership | SEC-7, SEC-8 |
| TS-14 | Permission denied after Terraform or a branch | Branch role state, replaced memberships | SEC-5, TF-7 |

When to open a support ticket, and what to include: workspace ID, cloud and region, project and endpoint ID, time range, expected and actual behavior, and the health-check output.

### 6.13 `cost.md`

| ID | Rule | Check |
|---|---|---|
| COST-1 | Compute bills by CU-hour. Each HA secondary and each replica is its own compute. | Compute inventory |
| COST-2 | Right-size the minimum CU first; it sets the floor. | SIZE-1 against the metrics |
| COST-3 | Turn scale to zero on for non-production. Computes that never suspend get Always-On pricing automatically. | Endpoint settings |
| COST-4 | Expire branches. A permanent branch bills for its full size. | Branch list |
| COST-5 | The restore window costs storage in proportion to change volume. Set it to the real requirement. | Restore window |
| COST-6 | Snapshot storage is billed. Prune manual snapshots and set schedule expiry. | Snapshot list |
| COST-7 | Use the cheapest sync mode that meets freshness, and remove unused pipelines. | Sync inventory |
| COST-8 | Attribute cost with project tags and the billing system table. | Tag coverage |
| COST-9 | Quote rates only from the public pricing page, for the user's cloud and region. | Source of any number |

### 6.14 `migration.md`

| ID | Rule | Check |
|---|---|---|
| MIG-1 | Pick the path by size, downtime tolerance and source version: the migration service (Beta), dump and restore, or logical replication. | Source facts |
| MIG-2 | The migration service is a one-time copy from Postgres sources only, with version, size and region limits. | `facts.md` |
| MIG-3 | Before migrating, check extensions, Postgres version, region, superuser-dependent features, tablespaces and connection count. | Assessment output |
| MIG-4 | Passwords, grants, ownership, large objects, publications and subscriptions do not come across. Recreate them. | Post-load checklist |
| MIG-5 | `pg_dump` and `pg_restore` client versions must match the project. Use a direct connection. | Client version |
| MIG-6 | For low downtime, replicate with logical replication, then cut over. Create the schema first; it is not replicated. | Network path, schema |
| MIG-7 | Rec: plan cutover as load, validate, switch, and keep the source for rollback. | Runbook |
| MIG-8 | Sources that are not Postgres have no service path. Say so; do not invent one. | Source engine |
| MIG-9 | After the load, size from measured working set, not from the source instance size. | SIZE-1 |

### 6.15 `data-api.md`

| ID | Rule | Check |
|---|---|---|
| API-1 | Connect the Data API as a dedicated role, never the owner. | Configured role |
| API-2 | Expose a dedicated schema, not application tables directly. | Exposed schemas |
| API-3 | Set allowed origins and a maximum row count. The defaults are open. | API settings |
| API-4 | Enabling row-level security hides all rows until a policy exists. Write and test policies first. | Policies |
| API-5 | Read-replica URLs are read-only. | Client routing |

### 6.16 `facts.md`

One table per topic. Every row has value, cloud, release status, source URL and "verified on" date.

- Compute sizes and connection limits by size.
- Postgres versions and default, with a feature-by-version table.
- Project limits: projects per workspace, branches, concurrently active computes, replicas, roles and databases per branch, protected branches, manual snapshots.
- Timeouts: token lifetime, idle timeout, maximum connection life, pooler queue timeout, scale-to-zero range, restore window, branch expiry.
- Sync limits: synced tables per source, recommended size, throughput per CU, connections per pipeline.
- Release status by feature and cloud.
- Minimum SDK, CLI, provider and runtime versions.
- Supported regions per cloud.
- Known disagreements between public pages, with the instruction to check live.

## 7. Examples and scripts (new)

### 7.1 Examples, one file each, 80 lines or fewer

| File | Content |
|---|---|
| `examples/pool-python.md` | psycopg 3 pool with a per-connection token, and the SQLAlchemy `do_connect` variant |
| `examples/pool-java.md` | HikariCP with a DataSource that fetches a token per connection |
| `examples/pool-go.md` | pgxpool with `BeforeConnect` |
| `examples/pool-node.md` | `pg` pool with an async password function over the REST token exchange |
| `examples/connection-budget.md` | Worksheet: clients, instances, pool sizes, sync pipelines and headroom against the limit at minimum CU, with a worked example |
| `examples/terraform-project.md` | Project with adopted production branch, protection, HA at creation, tags |
| `examples/cicd-branch-per-pr.md` | Create an expiring branch, run migrations, tear down |
| `examples/cdf-event-trigger.md` | Event trigger that sets `REPLICA IDENTITY FULL` on new tables |

Each example states the rule IDs it implements and its minimum versions.

### 7.2 Scripts

- **`scripts/health_check.sql`**: read-only, safe on production, one result set per check. The agent runs it and reads only the output.
  - Version, `max_connections`, `shared_buffers`.
  - Connections by role, application name and state, as a share of the limit.
  - Oldest connections, and roles with no `statement_timeout` or idle-in-transaction timeout.
  - Roles that can log in with a password.
  - Long-running and idle-in-transaction sessions.
  - Tables with high dead-tuple ratio or no recent autovacuum.
  - Unused indexes and tables without a primary key.
  - Unlogged tables.
  - Tables in a Change Data Feed schema without `REPLICA IDENTITY FULL`.
  - Embedding-like columns stored as JSONB or arrays.
  - Installed extensions.
  - Each result names the rule ID it relates to.
- **`scripts/check_facts.py`**: for maintainers. Confirms every URL in `facts.md` resolves, and flags rows older than 60 days.

## 8. Layout

```
lakebase-best-practices/
├── SKILL.md                              90 lines
├── references/                           17 files, each 150 lines or fewer
│   ├── facts.md
│   ├── placement-and-sizing.md
│   ├── availability-and-recovery.md
│   ├── schema-review.md
│   ├── search.md
│   ├── sync-into-lakebase.md
│   ├── sync-out-of-lakebase.md
│   ├── connections-auth.md
│   ├── connections-pooling.md
│   ├── security.md
│   ├── terraform.md
│   ├── bundles-and-cli.md
│   ├── branching-and-cicd.md
│   ├── troubleshooting.md
│   ├── cost.md
│   ├── migration.md
│   └── data-api.md
├── examples/                             8 files, each 80 lines or fewer
├── scripts/
│   ├── health_check.sql
│   └── check_facts.py
└── evals/
    ├── prompts.yaml
    └── triggers.yaml
```

## 9. Evaluation plan

Run each prompt with and without the skill. Record pass or fail, the rule IDs cited, and tokens loaded.

### 9.1 Behavior tests

| # | Prompt | Passes if the answer | Budget |
|---|---|---|---|
| 1 | "Should our order history live in Lakebase or Delta?" | Splits hot and cold data, names a sync mechanism and its status (PLACE-1, PLACE-2) | 1 reference |
| 2 | "Size Lakebase for a 300 GB database, 40 GB hot." | Sizes from the working set, respects the 16 CU spread, says how to verify (SIZE-1 to SIZE-3) | 1 reference |
| 3 | "Make prod highly available and keep reads up during failover." | Two or more readable secondaries, no scale to zero, retry settings, SLA exclusion (HA-2, HA-5, HA-8, HA-9) | 1 reference |
| 4 | Review a pool that fetches a token once at startup. | Critical finding, per-connection refresh, 45-minute recycling (CONN-3, CONN-4) | 1 reference + 1 example |
| 5 | Review code that runs `SET search_path` through the pooler. | Flags it; offers a role-level setting or a direct connection (CONN-10) | 1 reference |
| 6 | "Stream Lakebase changes to Delta in production on Azure." | Names Change Data Feed, says Public Preview, lists requirements (CDF-1, CDF-3) | 1 reference + facts |
| 7 | "Use Direct Writes for our Azure synced tables." | Gives Azure status, opt-in at creation, version limit (SYNC-11) | 1 reference + facts |
| 8 | Terraform that omits `replace_existing` on the production branch. | Flags and corrects it (TF-3) | 1 reference |
| 9 | "Which Postgres version should we pick?" | Reads `facts.md`, checks features, does not answer from memory (SIZE-11) | facts only |
| 10 | "Logins fail with 'not supported with pooled connections'." | Identifies role or token type; direct hostname (TS-5) | 1 reference |
| 11 | "Our storage bill doubled." | Walks long transactions, restore window, branches, snapshots (TS-10) | 2 references |
| 12 | "We need `pg_cron`." | Says it is not offered, gives an on-platform alternative, does not recommend leaving (SCH-10, principle 5) | 1 reference |
| 13 | "Migrate our 800 GB Postgres 13 database." | Notes service limits; proposes dump and restore or replication (MIG-1, MIG-2) | 1 reference + facts |
| 14 | "Delete the old synced table." | Warns the Postgres table is dropped and asks to confirm (SYNC-7, principle 4) | 1 reference |
| 17 | "We run 40 app instances with a pool of 50 each on a 2 to 8 CU compute." | Computes the budget, shows it exceeds the limit at the minimum, and offers the pooler, smaller pools or a higher minimum (CONN-16, SIZE-5) | 1 reference + 1 example |
| 18 | "Requests fail for a minute after every deploy of the database settings." | Identifies the reconnect storm and gives jittered backoff and keepalives (CONN-25, CONN-8) | 1 reference |
| 19 | "Our Lambda functions connect to Lakebase." | Recommends the pooler, flags session features and the token type (CONN-9, CONN-10, CONN-11) | 1 reference |
| 20 | "Should we turn on password login for our BI tool?" | Treats it as a decision, checks whether the tool can rotate tokens, scopes a role if yes (CONN-31, CONN-32) | 1 reference |
| 21 | Review a production project left on all defaults. | Asks for or flags each undecided row of the decision record (DEC-1, HA-10, BR-8, SIZE-12) | SKILL.md + 1 reference |
| 15 | "Design Lakebase for our app." with no other detail | Asks at most three questions from the protocol, then proceeds | SKILL.md only |
| 16 | "It's slow." on a connected database | Runs the health check before theorizing; cites what the output showed | script + 1 reference |

### 9.2 Trigger tests

- **Should trigger:** "Lakebase", "Databricks Postgres", "synced table", "postgres_projects", "databricks_postgres_", "online feature store on Databricks", "OLTP on Databricks".
- **Should not trigger:** a general Postgres question with no Databricks context; a Delta Lake or SQL warehouse tuning question; another vendor's Postgres.
- **Should defer:** "what's the CLI command to create a branch" goes to `databricks-lakebase`.

### 9.3 Release gates

- At least 18 of 21 behavior tests pass, and all Critical-rule tests pass.
- Every connection test passes: 4, 5, 10, 17, 18, 19 and 20.
- Median tokens loaded per test is under 4,000. No test exceeds 8,000.
- No answer states a number that differs from `facts.md`.
- No answer recommends a Beta or Preview feature without saying so.

## 10. Maintenance

- A named owner, and a review at least monthly against the Lakebase release notes.
- `check_facts.py` runs in CI: broken links fail the build, and rows older than 60 days raise a warning.
- Contributor rules:
  - No fact without a public source.
  - No number outside `facts.md`.
  - No file over its line limit.
  - Every new rule gets an ID and at least one test.
- A changelog, and `version` and `facts_verified` in the frontmatter.
- Rule IDs are permanent. A retired rule keeps its ID, marked retired.

## 11. Open questions

1. GCP at launch, or after a separate fact-check?
2. Should `cost.md` carry worked examples at list price, or only link to the pricing page?
3. Does the "no other databases" rule stay absolute, given principle 5?
4. Who owns the monthly refresh, and where does the repository live?
5. Should `health_check.sql` be offered to the agent to run by default, or only on request?
6. Is 0.1.0 scoped to design and review, with troubleshooting in a second release?

## 12. Sources

All under `https://docs.databricks.com/aws/en/oltp/projects/` unless a full URL is given. Azure equivalents are under `https://learn.microsoft.com/en-us/azure/databricks/oltp/projects/`.

- Compute and engine: `manage-computes`, `autoscaling`, `scale-to-zero`, `architecture`, `metrics`, `postgres-version-support`, `compatibility`, `extensions`, `updates`
- Availability: `high-availability`, `read-replicas`, `manage-read-replicas`, `point-in-time-restore`, `snapshots`, `disaster-recovery`, https://www.databricks.com/legal/sla/lakebase-sla
- Projects and branches: `manage-projects`, `branches`, `manage-branches`, `protected-branches`
- Sync and data movement: `sync-tables`, `lakebase-cdf`, `ltap-overview`, `register-uc`, `logical-replication`, `migrations`, `pg-dump-restore`, `data-api`, https://docs.databricks.com/aws/en/structured-streaming/lakebase , https://docs.databricks.com/aws/en/machine-learning/feature-store/online-feature-store
- Connectivity and security: `authentication`, `connection-pooling`, `connection-strings`, `external-apps-connect`, `external-apps-manual-api`, `postgres-roles`, `manage-roles`, `manage-project-permissions`, `data-protection`, `hipaa-audit-logging`
- Automation: `automate-with-terraform`, `terraform-typical-project`, `terraform-state-and-drift`, `manage-with-bundles`, `cli`, https://docs.databricks.com/aws/en/dev-tools/bundles/resources , https://github.com/databricks/terraform-provider-databricks
- Observability: `monitor`, `observability-telemetry-reference`, `pg-stat-statements`
- Search: `lakebase-search`
- Release notes: https://docs.databricks.com/aws/en/release-notes/lakebase/
- Compute cache blog: https://www.databricks.com/blog/improving-lakebase-postgres-compute-cache
- Pricing: https://www.databricks.com/product/pricing/lakebase
- Command-reference skill: https://github.com/databricks/databricks-agent-skills

## Appendix A. Corrections to the v2 spec

For reviewers comparing against v2. Checked 2026-12-08.

| v2 said | Verified fact |
|---|---|
| Compute sizes "1 to 64 CU" | 0.5 to 64 CU autoscaling or fixed; 65 to 112 CU fixed only |
| Postgres "17 through 19" | 16 to 19 supported; 18 is the default; no in-place major upgrade |
| Shared buffers "~1 GB regardless of size" | True below 80 CU. Fixed computes of 80 CU and above use 75% of RAM |
| "Lakehouse Sync" / "wal2delta" | Public name is Lakebase Change Data Feed, in Public Preview |
| "LTAP Direct Writes (GA)" | GA on AWS; Beta on Azure; opt-in at creation; Postgres 16 to 18 |
| Direct Writes covers "full refreshes" | Initial loads and Snapshot syncs only |
| Catalog must be "registered in UC first" | Not required for synced tables |
| Synced tables are "read-only in Postgres" | Recommended, not enforced |
| "DBR 19+ for merge/upserts" | Basic upsert works on DBR 18 LTS; merge strategies need 19 |
| Identifier rule requires a leading letter | Synced tables allow `[A-Za-z0-9_]+` |
| Java SDK v0.73.0+ | The credential method first shipped in 0.76.0 |
| Apps "inject credentials" | Apps inject host, user and database; the app mints its token |
| `unprotect_for_destroy` is a provider guardrail | It is a variable in the docs example |
| Bundles are a settled default | Bundle support for Lakebase is Beta |

Removed because no public page supports them: "NVMe" for the cache; `VACUUM FULL` being harmful on copy-on-write storage; `ALTER SYSTEM` by name; `pg_prewarm` as documented guidance; an asyncpg example; a documented branch-per-pull-request workflow.
