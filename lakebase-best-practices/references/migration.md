# Migrating a Postgres database into Lakebase

Load when: moving an existing Postgres database into Lakebase, or planning a cutover. Related: facts-versions-status.md (Release status, Minimum versions, Regions, Postgres versions), placement-and-sizing.md, connections-auth.md.

| ID | Rule | Check | Source |
|---|---|---|---|
| MIG-1 | Pick the path from four facts: source Postgres version, database size, tolerable write downtime, and network path. Use the decision table below. State the release status of the path you recommend. | Source version, size, downtime budget | [move-data-in-and-out](https://docs.databricks.com/aws/en/oltp/projects/move-data-in-and-out) |
| MIG-2 | The migration service is a one-time copy from a Postgres source. It does not replicate changes committed after its snapshot. It has limits on source version, source database size, databases per migration and regions, the target must run a recent Postgres version, and a branch can be the target of one migration only: see facts-limits-regions.md > Sync limits, Postgres versions, Regions and Release status. Terraform does not support it. | Limits against the source | [migrations](https://docs.databricks.com/aws/en/oltp/projects/migrations) |
| MIG-3 | Before any migration, check: extensions against the supported list, Postgres version, region, encoding (UTF8), event triggers, superuser-dependent features, tablespaces, and peak connection count against the target compute. For the migration service, run its assessment: blockers stop it, warnings must be acknowledged, and a completed assessment expires after 24 hours. | Assessment output; SCH-10 | [migration-assessment-checks](https://docs.databricks.com/aws/en/oltp/projects/migration-assessment-checks) |
| MIG-4 | Plan what does not come across with the migration service: role passwords; `SUPERUSER`, `REPLICATION` and `BYPASSRLS` attributes; object ownership and grants (objects are owned by a `migration-assistant` role); tablespace placement; large objects; publications and subscriptions; unsupported extensions. Recreate these on the target before cutover. | Post-load checklist below | [migrations](https://docs.databricks.com/aws/en/oltp/projects/migrations) |
| MIG-5 | For `pg_dump` and `pg_restore`, use client versions that match the project's Postgres version, on a direct connection, not the pooler. The docs recommend a native password role for these tools because a dump can outlast a 60-minute token. | `pg_dump --version`; hostname without `-pooler` | [pg-dump-restore](https://docs.databricks.com/aws/en/oltp/projects/pg-dump-restore) |
| MIG-6 | For low downtime, subscribe Lakebase to the source with logical replication, let it catch up, then cut over. It copies data, not schema: create the tables first, and apply later schema changes on both sides. It runs over public networking only. | Network path; schema present on target | [logical-replication](https://docs.databricks.com/aws/en/oltp/projects/logical-replication) |
| MIG-7 | Rec: write the cutover as a runbook: load, validate (row counts, sequences, constraints, a sample of queries), stop writes on the source, final sync, switch applications, and keep the source read-only for rollback until the new system has run cleanly. Rehearse it on a branch. | Runbook exists and was rehearsed | Recommendation |
| MIG-8 | The migration service accepts Postgres sources only. For other engines (SQL Server, MySQL, Oracle) there is no service path. Say so plainly, and do not invent one: schema and code conversion is a separate project. | Source engine | [migrations](https://docs.databricks.com/aws/en/oltp/projects/migrations) |
| MIG-9 | Rec: size the target from the measured working set and connection count, not from the source instance size. Start with headroom, then adjust from the cache hit rate after cutover (SIZE-1, SIZE-2). | Metrics after load test | Recommendation |

## Decision: which path

| Situation | Path | Status and notes |
|---|---|---|
| Postgres source within the service limits, one cutover point, write downtime during the copy is acceptable | Migration service | Beta. Copies roles, schema, data, indexes, constraints, triggers and row-level security policies. |
| Outside the service limits (older version, larger database, unavailable region), or a file-based copy is wanted | `pg_dump` and `pg_restore` | Downtime for the length of dump plus restore. Works for any size the window allows. |
| Writes must continue until cutover | Logical replication, Lakebase as subscriber | Public networking only. Needs the schema created first. |
| Source is not Postgres | No service path (MIG-8) | Convert schema and code first, then load. |

## Post-load checklist (MIG-4)

1. Set a password for each role that logs in with one, or move the role to OAuth (CONN-1).
2. Reassign ownership and re-apply grants. After the migration service, objects belong to `migration-assistant`.
3. Recreate anything not copied: large objects, publications, subscriptions, replacements for unsupported extensions.
4. Check sequences are ahead of the data, and that materialized views are populated.
5. Run the application's test suite against a branch of the target.
6. Decide password login on purpose (CONN-31). Starting a migration turns password connections on for the whole project, and they stay on afterwards.
7. Fill in the decision record for the new project: HA, branch protection, autoscaling range, restore window.

## Notes

- The migration service reads the source through a Unity Catalog PostgreSQL connection that uses username and password authentication. The creator needs `USE CONNECTION` on it and CAN MANAGE on the target project.
- Target database names must not already exist on the target branch.
- Source roles managed by the source's hosting provider are skipped.
- Migration commands need recent SDK and CLI versions: facts-versions-status.md > Minimum versions.
- Region exclusions differ by cloud: facts-limits-regions.md > Regions.
- Logical replication between two Lakebase databases in the same region is not supported.
