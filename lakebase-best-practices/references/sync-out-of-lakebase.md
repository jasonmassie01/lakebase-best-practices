# Sync out of Lakebase

Load when: sending Lakebase changes to Delta, querying Lakebase from the lakehouse, or replicating to another Postgres. Related: facts-versions-status.md (Release status, Postgres versions), security.md (grants), examples/cdf-event-trigger.md.

| ID | Rule | Check | Source |
|---|---|---|---|
| CDF-1 | Lakebase Change Data Feed (CDF) is the supported path from Lakebase tables to Delta tables in Unity Catalog. It is in Public Preview and must be enabled as a preview. Say so before recommending it for production. | facts-versions-status.md > Release status | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| CDF-2 | A feed is configured per Postgres schema, one feed per schema, and includes every current and future table in it. Put tables that must not be replicated in a different schema. | Schema layout | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| CDF-3 | A table takes part only if it has `REPLICA IDENTITY FULL`. Set it on existing tables and add an event trigger so new tables get it. A table with zero rows does not appear until it has data. | Snippet below | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| CDF-4 | Adding a column, dropping a column or changing a type triggers a re-snapshot: the whole table is re-read and rewritten in Delta. Schedule schema changes on large tables. | Migration plan | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| CDF-5 | Destination limits: no row filters or column masks on destination tables (the feed stops writing), do not enable Delta change data feed on them, no catalogs on default storage, and no managed storage reachable only through a private endpoint. Partitioned source tables fail. | Destination catalog settings; SCH-2 | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| CDF-6 | Output is a history table per source table, `lb_<table>_history`, with change type, LSN, transaction ID and timestamp columns. It is a change log, not current state. Build current-state tables downstream, and apply governance there. | Consumer queries | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| UC-1 | Registering a Lakebase database in Unity Catalog creates a read-only catalog. It can be queried and browsed only from serverless compute; Pro and classic warehouses and classic compute return a permission error. | Compute type of the consumer | [register-uc](https://docs.databricks.com/aws/en/oltp/projects/register-uc) |
| UC-2 | Queries through the registered catalog run on Lakebase compute and compete with the application. Keep heavy scans and aggregates on Delta (via CDF) and use the catalog for small lookups and joins. | Query load on the endpoint during lakehouse queries | [register-uc](https://docs.databricks.com/aws/en/oltp/projects/register-uc) |
| UC-3 | Two permission systems apply. Unity Catalog privileges control the catalog path. Postgres roles and grants control direct connections. They are independent: changing one does not change the other. | Both sets of grants for each consumer | [register-uc](https://docs.databricks.com/aws/en/oltp/projects/register-uc) |
| UC-4 | A database on a branch cannot be registered as its own catalog; the branch inherits the parent's registration. Rec: create synced tables and feeds from the workspace that owns the project, and confirm the catalogs involved are accessible in that workspace. | Workspace catalog bindings | [register-uc](https://docs.databricks.com/aws/en/oltp/projects/register-uc) |
| UC-5 | Lakebase can publish to or subscribe from another Postgres with logical replication. It runs over public networking only (no Private Link), on the primary compute, and copies data but not schema or later schema changes. Replication between two Lakebase databases in the same region is not supported. | Network path; target tables exist | [logical-replication](https://docs.databricks.com/aws/en/oltp/projects/logical-replication) |

## Decision: which path out

| Need | Use | Status |
|---|---|---|
| Analytics, history, or ML on Lakebase data without loading the database | Change Data Feed to Delta | Public Preview |
| Occasional lookup or join from a notebook or SQL warehouse | Registered catalog on serverless compute | See facts-versions-status.md > Release status |
| Feed another Postgres, or cut over with low downtime | Logical replication | See facts-versions-status.md > Release status |
| One-time export to files | `pg_dump` over a direct connection | Available |

## Snippets

CDF-3: set replica identity on every existing table in a schema.

```sql
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT table_schema, table_name FROM information_schema.tables
           WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
  LOOP
    EXECUTE format('ALTER TABLE %I.%I REPLICA IDENTITY FULL;', r.table_schema, r.table_name);
  END LOOP;
END $$;
```

CDF-3: find tables that are not ready. Only `full` is ready.

```sql
SELECT n.nspname, c.relname, c.relreplident
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND n.nspname = 'public' AND c.relreplident <> 'f';
```

## Notes

- CDF needs the configuring identity to have CAN MANAGE on the project, and `USE CATALOG`, `USE SCHEMA` and `CREATE TABLE` on the destination.
- Dropping a source table keeps its Delta history table. Deleting the feed keeps destination tables by default.
- Types without a direct Delta equivalent arrive as STRING. Check the type mapping before relying on a column downstream.
- A logical replication subscription needs a member of `databricks_superuser`, or a role with both `pg_create_subscription` and `CREATE` on the database.
