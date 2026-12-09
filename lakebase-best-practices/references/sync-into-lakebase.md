# Sync into Lakebase

Load when: moving Unity Catalog data into Lakebase with synced tables or the streaming sink. Related: facts-limits-regions.md (Sync limits, Release status), connections-pooling.md (connection budget).

| ID | Rule | Check | Source |
|---|---|---|---|
| SYNC-1 | Choose the mode by freshness. Snapshot copies everything each run. Triggered and Continuous apply changes incrementally and need a change data feed on the source: write-time change data feed, or automatic change data feed. | Freshness target; source change feed | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-2 | When more than about 10% of source rows change between runs, use Snapshot. It is the more efficient mode at that change rate. | Change rate per cycle | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-3 | The primary key is required and cannot be changed after creation. Rows with a null key are excluded. Duplicate keys fail the pipeline unless a timeseries key is set to keep the latest row. | `SELECT key, count(*) ... HAVING count(*) > 1` and null count on the source | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-4 | Treat synced tables as read-only in Postgres. The supported operations are read queries, `CREATE INDEX` and `DROP TABLE`. Writes are possible for privileged roles but are overwritten by the sync. | Application write paths; grants on the table | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-5 | Only additive schema changes carry through in Triggered and Continuous modes. A change to the key, the timeseries key, or any non-additive change means delete and recreate the synced table. | Planned source schema changes | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-6 | A full refresh keeps the old copy until the new one completes, and both count toward the branch storage quota. Plan storage for two copies. | Table size against quota | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-7 | Deleting a synced table from Unity Catalog also drops the Postgres table. Confirm with the user before any delete. | Before delete | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-8 | Each synced table can use up to 16 connections, which count toward the connection limit. Include them in the connection budget (CONN-16). | Synced table count times 16 against the limit | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-9 | `CREATE INDEX` on a synced table blocks sync writes, and `CONCURRENTLY` is not supported because synced tables are partitioned. If a build runs more than 20 minutes while a sync waits, that sync fails and is not retried automatically. Build outside sync windows. | Index build time against the sync schedule | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-10 | Database, schema and table names may contain only letters, digits and underscores. Prefer lowercase so Postgres needs no quoting. Null bytes in source strings or nested types fail the sync: clean them or convert to BINARY. | Source names; `0x00` errors in pipeline events | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-11 | LTAP Direct Writes speeds up the initial load in every mode and every Snapshot sync. It does not speed up incremental updates. It is opt-in when the synced table is created and cannot be added later. Only B-tree indexes keep later full loads on this path. Status differs by cloud and it has a Postgres version limit: see facts-versions-status.md > Release status. | Sync settings; index types | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-12 | Application roles get no access automatically. After the table is created, grant `USAGE` on its schema and `SELECT` on the table to each role that reads it. | `\dp` on the synced table | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SYNC-13 | For streaming writes use the Lakebase and PostgreSQL sink (format `postgresql`). Upsert by key with the `upsertkey` option. Merge strategies, `mergeSchema` and interval types need a newer runtime: see facts-versions-status.md > Minimum versions. On serverless compute use `Trigger.AvailableNow()`. Real-time mode is classic compute only. | Runtime version; trigger | [structured-streaming/lakebase](https://docs.databricks.com/aws/en/structured-streaming/lakebase) |
| SYNC-14 | Do not assume the streaming sink propagates deletes. The public page documents inserts and upserts only. If deletes matter, use a synced table or handle them explicitly. | Delete requirement | [structured-streaming/lakebase](https://docs.databricks.com/aws/en/structured-streaming/lakebase) |
| SYNC-15 | Rec: delete synced tables, pipelines and online stores that are no longer read. They keep using compute, storage and connections. | Inventory against readers | Recommendation |

## Decision: sync mode

| Need | Mode | Source requirement | Notes |
|---|---|---|---|
| Daily or hourly refresh, or more than about 10% of rows change per run | Snapshot | Readable with `SELECT` | Full copy each run. Benefits from LTAP Direct Writes. |
| Minutes-level freshness, small share of rows change | Triggered | Change data feed | Runs on a schedule or on table update. Short intervals (under 5 minutes) get expensive; use Continuous instead. |
| Seconds-level freshness | Continuous | Change data feed | Pipeline runs all the time. Highest cost. |

## Sizing notes

- Throughput scales with compute size, and incremental modes are much slower per CU than Snapshot. Numbers: facts-limits-regions.md > Sync limits. For a large backlog, compare rows to load against rows per second per CU before choosing a mode.
- A recommended size ceiling applies to tables that refresh, and a cap applies to synced tables per source table: facts-limits-regions.md > Sync limits.
- For embeddings, install the vector extension first, then map array columns to `vector(n)` or `halfvec(n)` with `type_overrides` at creation (SRCH-2).
- Online feature stores publish through the Feature Engineering client with the same three modes and the same key and change-feed requirements.
