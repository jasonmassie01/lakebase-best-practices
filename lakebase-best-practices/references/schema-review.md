# Schema and query review

Load when: reviewing DDL, indexes, queries, vacuum settings or extensions for a Lakebase database. Related: facts-versions-status.md (Postgres versions), search.md (embeddings), sync-out-of-lakebase.md (CDF), connections-pooling.md (timeouts).

| ID | Rule | Check | Source |
|---|---|---|---|
| SCH-1 | Do not carry Delta-style partitioning into Postgres. Partitioning by a low-cardinality column (region, status, tenant) adds planning cost and rarely helps point lookups. Use range partitions on time only to drop a hot window cheaply, and age older data to Delta. | Partition keys and partition count | Recommendation |
| SCH-2 | Partitioned tables are not supported by Change Data Feed and fail in a feed schema. Keep them in a schema without a feed. | Partitioned tables in feed schemas (snippet) | [lakebase-cdf](https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf) |
| SCH-3 | Every lookup predicate and join key on a hot path has a supporting index. Confirm with `EXPLAIN (ANALYZE, BUFFERS)`: look for sequential scans on large tables and high shared read counts, which are cache misses served from storage. | Plans of the top queries by total time | Recommendation |
| SCH-4 | Rec: prefer narrow composite and covering (`INCLUDE`) indexes so hot lookups can be index-only. Drop indexes that are never scanned on write-heavy tables: each one costs writes, cache and vacuum work. | Unused indexes (snippet) | Recommendation |
| SCH-5 | Rec: promote JSONB keys used in filters or joins to typed columns with indexes. Move large payloads out of rows that are updated often, into a sibling table keyed by the same ID. | JSONB predicates; row width of high-churn tables | Recommendation |
| SCH-6 | Parameters cannot be set at the instance level. Tune autovacuum per table with storage parameters on high-churn tables, and use role or database level settings for the rest. | `pg_class.reloptions` (snippet) | [compatibility](https://docs.databricks.com/aws/en/oltp/projects/compatibility) |
| SCH-7 | Long-running and idle-in-transaction sessions hold back cleanup, so dead rows and storage grow. Find them, fix the client, and set timeouts on application roles (CONN-27). End the blocking session before a manual `VACUUM`, or it reclaims nothing. Also check the table has not switched autovacuum off (`reloptions`). | `pg_stat_activity` (snippet) | Recommendation |
| SCH-8 | Rec: do not use `VACUUM FULL` or `CLUSTER` as routine maintenance. Both take an exclusive lock and rewrite the table. Fix the cause of bloat (SCH-6, SCH-7) and rebuild bloated indexes with `REINDEX CONCURRENTLY`. | Scheduled maintenance jobs | Recommendation |
| SCH-9 | Unlogged tables are kept on compute local storage and are lost on restart or scale to zero. Temporary tables use the same local disk, which is limited. Do not keep data that must survive in either. | `relpersistence = 'u'` (snippet) | [compatibility](https://docs.databricks.com/aws/en/oltp/projects/compatibility) |
| SCH-10 | Check every extension against the supported list for the project's Postgres version before depending on it. Availability differs by version, and some widely used extensions are not offered. If one is missing, say so and give the closest on-platform alternative. | `pg_available_extensions`; extensions page | [extensions](https://docs.databricks.com/aws/en/oltp/projects/extensions) |
| SCH-11 | Synced tables are owned by a system role. Owner-only commands, including per-table storage parameters and row-level security, cannot be applied to them. They are also partitioned, which limits index builds (SYNC-9). | Table owner | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SCH-12 | Rec: give every table a primary key. Synced tables require one on the source, replication and change capture work best with one, and tables without one are hard to deduplicate. | Tables without a primary key (snippet) | Recommendation |

## Also check in a review

- Tablespaces are not supported; `CREATE TABLESPACE` errors. Remove tablespace clauses from migrated DDL.
- There is no superuser. DDL that needs one (for example some `CREATE EXTENSION` or `ALTER SYSTEM` statements) must be rewritten.
- `pg_stat_statements` data is not kept across a restart or scale to zero. Capture it before the compute suspends when diagnosing.
- Autovacuum analyzes partitions but not the partitioned parent. Run `ANALYZE` on the parent after large changes.
- Embeddings belong in `vector` or `halfvec` columns (SRCH-1).

## Snippets

SCH-4: indexes never scanned since statistics were last reset. Exclude primary key and unique indexes before dropping.

```sql
SELECT s.schemaname, s.relname, s.indexrelname, pg_size_pretty(pg_relation_size(s.indexrelid)) AS size
FROM pg_stat_user_indexes s JOIN pg_index i ON i.indexrelid = s.indexrelid
WHERE s.idx_scan = 0 AND NOT i.indisunique
ORDER BY pg_relation_size(s.indexrelid) DESC;
```

SCH-12: tables without a primary key.

```sql
SELECT n.nspname, c.relname
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND NOT EXISTS (SELECT 1 FROM pg_constraint p WHERE p.conrelid = c.oid AND p.contype = 'p');
```

SCH-7: sessions holding a transaction open.

```sql
SELECT pid, usename, application_name, state, now() - xact_start AS xact_age, left(query, 80) AS query
FROM pg_stat_activity
WHERE xact_start IS NOT NULL AND now() - xact_start > interval '5 minutes'
ORDER BY xact_start;
```

SCH-6: per-table autovacuum on a high-churn table, and how to see what is set. Values are a starting point to test.

```sql
ALTER TABLE app.sessions SET (autovacuum_vacuum_scale_factor = 0.02, autovacuum_analyze_scale_factor = 0.02);
SELECT relname, reloptions FROM pg_class WHERE reloptions IS NOT NULL AND relkind = 'r';
```

SCH-6, SCH-7: tables with many dead rows or no recent autovacuum. These counters can reset when a compute restarts.

```sql
SELECT schemaname, relname, n_live_tup, n_dead_tup, last_autovacuum
FROM pg_stat_user_tables
WHERE n_dead_tup > 10000
ORDER BY n_dead_tup DESC LIMIT 20;
```

SCH-9, SCH-2: unlogged tables, and partitioned tables.

```sql
SELECT n.nspname, c.relname,
       CASE WHEN c.relpersistence = 'u' THEN 'unlogged' ELSE 'partitioned' END AS finding
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE (c.relpersistence = 'u' AND c.relkind = 'r') OR c.relkind = 'p';
```
