# lakebase-best-practices

An agent skill that gives an AI coding assistant sourced judgment about Databricks Lakebase Postgres (Autoscaling): what to choose, what to flag in a review, and how to diagnose a problem. It covers four modes: design, review, implement and troubleshoot.

It is a companion to the `databricks-lakebase` skill in [databricks/databricks-agent-skills](https://github.com/databricks/databricks-agent-skills). That skill is the command reference. This one holds the best practices and defers to it for CLI and SDK syntax.

This is not an official Databricks product. Product facts were checked against public Databricks documentation on 2026-12-08, on AWS and Azure. Lakebase changes quickly: check the live system or the linked docs before relying on a number.

## What it covers

| Area | File |
|---|---|
| Lakebase or Delta Lake, compute sizing, scale to zero | `references/placement-and-sizing.md` |
| High availability, read replicas, restore, snapshots | `references/availability-and-recovery.md` |
| Connections: tokens, roles, login failures | `references/connections-auth.md` |
| Connections: pooling, limits, session state, reconnects | `references/connections-pooling.md` |
| Schema, index and vacuum review | `references/schema-review.md` |
| Vector and text search | `references/search.md` |
| Sync with Unity Catalog, both directions | `references/sync-into-lakebase.md`, `references/sync-out-of-lakebase.md` |
| Roles, row-level security, networking, audit | `references/security.md` |
| Terraform, bundles, CLI, branching and CI/CD | `references/terraform.md`, `references/bundles-and-cli.md`, `references/branching-and-cicd.md` |
| Troubleshooting playbooks | `references/troubleshooting.md` |
| Cost, migration, Data API | `references/cost.md`, `references/migration.md`, `references/data-api.md` |
| Production decisions to make on purpose | `references/decisions.md` |
| Versions, limits, regions, release status | `references/facts-*.md` |

There are 205 rules, each with a permanent ID (for example `CONN-3`), a way to check it, and a source link. Rules marked "Rec:" are recommendations, not documented product behavior.

## Install

Copy the `lakebase-best-practices/` directory into your agent's skills directory.

Claude Code, for all projects:

```bash
git clone https://github.com/jasonmassie01/lakebase-best-practices.git
cp -R lakebase-best-practices/lakebase-best-practices ~/.claude/skills/
```

Claude Code, for one project: copy it to `<project>/.claude/skills/` instead.

Other agents that support skills in the `SKILL.md` format: copy the directory to wherever that agent loads skills from. For an agent without skill support, tell it to read `lakebase-best-practices/SKILL.md` first and follow its routing table.

Install `databricks-lakebase` as well if you want command syntax (`databricks aitools install`).

## Use

The skill triggers on questions about Lakebase, Databricks Postgres, synced tables, OLTP or online feature stores on Databricks, and the Lakebase Terraform and bundle resources. Examples:

- "Should our order history live in Lakebase or in Delta?"
- "Size Lakebase for a 300 GB database with 40 GB of hot data."
- "Review this connection pool. It talks to Lakebase." (paste the code)
- "We run 40 app instances with a pool of 50 each on a 2 to 8 CU compute. Is that OK?"
- "Logins fail with 'not supported with pooled connections'."
- "Review our project before go-live." (the skill produces a decision record: HA, branch protection, password login, autoscaling range and more)
- "Our Lakebase database is slow. Find out why."

What to expect in answers:

- **Design:** a placement table, a topology, a connection plan with a connection budget, and a decision record.
- **Review:** findings ranked Critical, Performance, Operational, each with a rule ID, a corrected snippet and a source.
- **Troubleshoot:** the checks run, what each showed, the cause, the fix, and how to confirm it.
- At most three clarifying questions, and the release status and cloud of any Beta or Preview feature it recommends.

### Health check script

`scripts/health_check.sql` is a read-only diagnostic. It runs inside `BEGIN READ ONLY`, changes nothing, and is safe on production. The skill tells the agent to run it when it has a connection. You can also run it yourself:

```bash
psql "host=<endpoint-host> dbname=<database> user=<role> sslmode=require" -X -f lakebase-best-practices/scripts/health_check.sql
```

It prints 20 sections, each tagged with the rule IDs it relates to: connections by role and application against the limit, long and idle-in-transaction sessions, roles without timeouts, dead rows, tables with autovacuum off, sequential-scan-heavy tables, top statements, unused indexes, tables without a primary key, unlogged tables, replica identity, embeddings stored as JSON, extensions, sizes, and row-level security that is not forced. Seeing other sessions' details needs the `pg_monitor` role.

## Context budget

The skill is built to load little. `SKILL.md` is about 1,350 tokens. A request should open one reference file, and at most one example. In testing the median request loaded about 3,700 tokens.

## Test results

Full details are in [docs/TESTING.md](docs/TESTING.md). Summary for v0.2.0:

| Test | Result |
|---|---|
| Behavior tests, 20 prompts | 20 of 20 pass with the skill, 3 of 20 without |
| Connection tests (7 of the 20) | All pass |
| Trigger selection, 32 prompts | 32 of 32 correct |
| Context loaded per request | Median about 3,700 tokens, maximum about 6,300 |
| Health check on real Lakebase | Runs clean on Postgres 16, 17, 18 and 19 |
| Seeded faults, "the database is slow" (15 planted) | 8 to 9 found with the skill, 3 without |
| Seeded faults, go-live review (15 planted) | 13 found with the skill, 10 without |

Read these with the caveats in the testing document. The main ones:

- The test criteria were written from the skill's own rules, so they favor it.
- Three prompt tests were re-run after fixes they prompted.
- The skill found more problems but did not improve root-cause ranking in the live "slow" scenario.
- Skill loading was simulated by telling the agent to read `SKILL.md`.
- Nothing was tested live on Azure or GCP. GCP facts were not checked at all.
- The pool examples were syntax-checked (Python, Go, Node) but not run against an endpoint, and the Java example was not compiled.

## Repository layout

```
lakebase-best-practices/     the skill: SKILL.md, references/, examples/, scripts/, evals/
docs/TESTING.md              test method, results and limits
docs/SPEC.md                 the design spec the skill was built from
tests/                       test inputs, answers, grades and the live test harness
```

## Maintain

```bash
python3 lakebase-best-practices/scripts/lint.py lakebase-best-practices     # size limits, rule IDs, router targets
python3 lakebase-best-practices/scripts/check_facts.py                      # source links resolve; facts not older than 60 days
```

Rules for changes: no product fact without a public source; volatile numbers live in the `facts-*.md` files; no reference file over 150 lines or 9,000 characters; rule IDs are permanent; every new rule gets a test in `evals/prompts.yaml`. Review against the [Lakebase release notes](https://docs.databricks.com/aws/en/release-notes/lakebase/) at least monthly.

To re-run the live tests against your own workspace, see `tests/live/`: `seed.sql` plants the faults listed in `FAULTS.md`, and the shell tools need `DBX_PROFILE` set to a Databricks CLI profile. Use a scratch project and delete it afterwards.

## License

Apache License 2.0. See [LICENSE](LICENSE).
