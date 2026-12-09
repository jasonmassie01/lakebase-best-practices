---
name: lakebase-best-practices
description: Design, size, review and troubleshoot Databricks Lakebase Postgres. Use for OLTP, agent state, online feature stores on Databricks, Lakebase vs Delta Lake placement, compute sizing, high availability, schema or query review, connection pooling and OAuth, sync with Unity Catalog, Terraform or bundle review, Postgres migration, and diagnosing slow queries, connection errors, sync failures or cost. For command syntax use databricks-lakebase.
license: Apache-2.0
metadata:
  version: "0.2.0"
  facts_verified: "2026-12-08"
---

# Lakebase best practices

Judgment for Lakebase Postgres (Autoscaling) on AWS and Azure: what to choose, what to flag, how to diagnose. Command syntax lives in the `databricks-lakebase` skill; name the operation and defer to it.

## Always true

1. Lakebase for low-latency reads and writes and mutable state. Delta Lake for scans and history. Both, bridged by sync, when one entity needs both.
2. Size for the working set, not total data. A cache miss is a network read from storage.
3. Managed Postgres: no superuser, no host access, parameters at session, database or role level only.
4. Session state and unlogged tables do not survive a restart or suspend.
5. Connections are the most common failure. Every design states its connection plan and budget.
6. Never state a version, limit, region or release status from memory. Use the number in the rule; if the rule has none, open the one `facts-*.md` file it names, or check the live system (`SHOW max_connections`, `SELECT version()`, endpoint settings). Live values win.

## How to work

- Public sources only. Rules marked "Rec:" are recommendations, not product behavior; say so.
- Name the release status and cloud of every Beta or Preview dependency. Never recommend one for production without that flag.
- Confirm before destructive actions: deleting a project, branch or synced table, resetting a branch, dropping objects.
- Do not recommend other databases. If a requirement is not met, say so and give the closest on-platform alternative.
- Ask at most three questions in total, counting every request for information (no extra "also confirm" items), and only for inputs that change the answer: cloud and region; Postgres version; hot data size and peak concurrency; uptime and read-continuity need; freshness target; regulated data. Otherwise state assumptions and proceed.

## Load one file

Context is the budget. Open ONE file from `references/` for the request, answer from it, and open a second only when a rule you need names it. Open at most one `examples/` file. Do not open a `facts-*.md` file unless a needed value is missing from the rule.

| User intent | Open |
|---|---|
| Lakebase or Delta? Compute size, autoscaling range, scale to zero | `placement-and-sizing.md` |
| Uptime, HA, failover, replicas, restore, backups | `availability-and-recovery.md` |
| Review DDL, queries, indexes, vacuum, extensions | `schema-review.md` |
| Vector or text search | `search.md` |
| Unity Catalog data into Lakebase (synced tables, streaming) | `sync-into-lakebase.md` |
| Lakebase data into Delta, lakehouse queries on Lakebase | `sync-out-of-lakebase.md` |
| Tokens, which role to connect as, login failures, pool token code | `connections-auth.md`, plus one `examples/pool-*.md` if code is needed |
| Pooling, connection limits, session state, timeouts, reconnects | `connections-pooling.md`, plus `examples/connection-budget.md` if sizing |
| Roles, row-level security, networking, audit | `security.md` |
| Terraform | `terraform.md` |
| Bundles, CLI or SDK automation | `bundles-and-cli.md` |
| Branches, CI/CD, schema migrations | `branching-and-cicd.md` |
| Slow, failing or erroring | `troubleshooting.md`. With a connection, first run `scripts/health_check.sql` with `psql -X -f` (read-only, safe on production). Run it, do not open it: reason from its output |
| Unexpected cost | `cost.md` |
| Bring a Postgres database in | `migration.md` |
| Data API | `data-api.md` |
| New production design, or go-live review | `decisions.md` first, then at most two files it names. With a connection, also run `scripts/health_check.sql` and report what it flags |
| A value no rule states | `facts-compute-connections.md`, `facts-versions-status.md` or `facts-limits-regions.md` |

## Output

- **Design:** placement table (entity, engine, sync mechanism, freshness target); topology (project and branches, compute range, HA and replicas, auth, automation tool); connection plan with budget (CONN-16); the decision record from `decisions.md`; assumptions and each Beta or Preview dependency with its cloud.
- **Review:** findings ranked Critical, Performance, Operational. Each: rule ID, location, reason, corrected snippet, source. If nothing is wrong, say so in one line.
- **Implement:** complete runnable artifacts in the user's language and tool, with minimum versions. Syntax follows `databricks-lakebase`.
- **Troubleshoot:** symptom restated, checks run and what each showed, cause, fix, how to confirm the fix.

Rule prefixes: PLACE, SIZE placement-and-sizing; HA, REPL, REC availability-and-recovery; SCH schema-review; SRCH search; SYNC sync-into-lakebase; CDF, UC sync-out-of-lakebase; CONN-1 to 6, 13, 15, 30 to 34 connections-auth, other CONN connections-pooling; SEC security; TF terraform; DAB, CLI bundles-and-cli; BR, CI branching-and-cicd; TS troubleshooting; COST cost; MIG migration; API data-api; DEC decisions.
