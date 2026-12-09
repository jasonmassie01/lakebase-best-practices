# Placement and sizing

Load when: deciding Lakebase versus Delta Lake, choosing a compute range, scale to zero, or a Postgres version. Related: `connections-pooling.md` (connection budget), `availability-and-recovery.md` (HA).

| ID | Rule | Check | Source |
|---|---|---|---|
| PLACE-1 | Put point lookups, short transactions and mutable app or agent state in Lakebase. Put scans, aggregates, history and training data in Delta Lake. | Query shapes per entity | [ltap-overview][lt] |
| PLACE-2 | When one entity needs both, keep the hot window in Lakebase and the rest in Delta. Name the mechanism and its status: synced tables bring Unity Catalog data into Lakebase (GA); Change Data Feed streams Lakebase changes to Delta (Public Preview); or the application ages rows out on a schedule. | Retention need versus access pattern | [ltap-overview][lt] |
| PLACE-3 | Region is fixed to the workspace region. Confirm Lakebase is offered there before designing. | `facts-limits-regions.md` > Regions | [manage-projects][mp] |
| SIZE-1 | Estimate the working set (hot rows plus their indexes). Choose a minimum CU whose compute cache holds it: the cache is up to 75% of RAM at about 2 GB per CU. | Working set size and cache size on the Metrics tab | [metrics][me] |
| SIZE-2 | Target a cache hit rate of 99% or better for OLTP. Below that, raise the minimum CU before adding indexes. | Cache hit rate metric | [metrics][me] |
| SIZE-3 | Maximum minus minimum must be 16 CU or less. | Proposed range | [manage-computes][mc] |
| SIZE-4 | Above 64 CU a compute is fixed size, up to 112 CU, with no autoscaling. | Peak need | [manage-computes][mc] |
| SIZE-5 | An autoscaling compute's connection limit is the limit of the smaller of its maximum CU and 8 times its minimum CU. A low minimum caps connections. | `SHOW max_connections`; `facts-compute-connections.md` > Connection limits | [manage-computes][mc] |
| SIZE-6 | Budget connections: app pools across all instances, plus up to 16 per sync pipeline, plus admin headroom. See CONN-16. | Sum against the limit of the effective size (SIZE-5) | [sync-tables][st] |
| SIZE-7 | Scale to zero needs a maximum of 32 CU or less and no HA. It is on by default for the production branch, with a 24-hour timeout. | Endpoint settings | [scale-to-zero][sz] |
| SIZE-8 | For latency-sensitive production, turn scale to zero off or lengthen the timeout. A resumed compute starts with an empty cache and no session state. | Latency target after idle | [scale-to-zero][sz] |
| SIZE-9 | Rec: keep each request to few round trips. Batch statements, use set-based SQL, keep transactions short. | Statements per request | Recommendation |
| SIZE-10 | Rec: strict tenant isolation means separate projects. Tenants in one project share compute, connections and vacuum capacity. | Tenancy requirement | Recommendation |
| SIZE-11 | Choose the Postgres version after checking each needed feature and extension against it. There is no in-place major upgrade; changing later means a new project and a migration. | `facts-versions-status.md` > Postgres versions | [postgres-version-support][pv] |
| SIZE-12 | Set the minimum and maximum CU on purpose and record why. Do not keep the range the project was created with. | Endpoint range against SIZE-1 to SIZE-6 | [manage-computes][mc] |

## Sizing method

1. Working set: hot rows plus indexes, in GB. On a running system read "working set size" on the Metrics tab; before launch, estimate it.
2. Minimum CU: working set / (2 GB x 0.75), rounded up. Then check SIZE-5: does the connection budget fit at this minimum?
3. Maximum CU: peak CPU and memory need, within minimum + 16 (SIZE-3). If scale to zero is required, the maximum must stay at 32 CU or less (SIZE-7).
4. After go-live: read cache hit rate and working set size weekly at first, and adjust the minimum. State this follow-up in every sizing answer.

Do not give a CU number without the working set, or without labelling it an assumption.

## What a suspend drops

Scale to zero (or any restart) clears: the compute cache, temp tables, prepared statements, session settings, advisory locks, `LISTEN/NOTIFY` registrations, unlogged table contents and `pg_stat_statements` data. Applications that depend on session state need scale to zero off. Source: [scale-to-zero][sz], [compatibility][co].

## Decision: scale to zero

| Situation | Choice |
|---|---|
| Dev, test, CI branches | On, short timeout |
| Production with a latency target after idle | Off, or a timeout longer than the longest idle gap |
| HA endpoint, or maximum above 32 CU | Not available |

Do not quote a wake-up time beyond the documented "a few hundred milliseconds"; the cache is cold afterwards.

[lt]: https://docs.databricks.com/aws/en/oltp/projects/ltap-overview
[mp]: https://docs.databricks.com/aws/en/oltp/projects/manage-projects
[me]: https://docs.databricks.com/aws/en/oltp/projects/metrics
[mc]: https://docs.databricks.com/aws/en/oltp/projects/manage-computes
[st]: https://docs.databricks.com/aws/en/oltp/projects/sync-tables
[sz]: https://docs.databricks.com/aws/en/oltp/projects/scale-to-zero
[pv]: https://docs.databricks.com/aws/en/oltp/projects/postgres-version-support
[co]: https://docs.databricks.com/aws/en/oltp/projects/compatibility
