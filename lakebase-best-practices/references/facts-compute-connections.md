# Lakebase facts: compute, connection limits and timeouts

Load when: the answer needs one of these values and the rule you are using does not state it. Verified on 2026-12-08 against public docs. Live values win: check the running system or the linked page. Azure pages mirror these under `learn.microsoft.com/en-us/azure/databricks/oltp/projects/`.

## Compute

| Fact | Value | Source |
|---|---|---|
| Autoscaling or fixed | 0.5 CU, then integers 1 to 64 CU | [manage-computes][mc] |
| Larger sizes | 65 to 112 CU, fixed size only (UI offers 80, 96, 112) | [manage-computes][mc] |
| RAM per CU | About 2 GB (0.5 CU is about 1 GB) | [manage-computes][mc] |
| Autoscaling spread | Maximum minus minimum <= 16 CU | [manage-computes][mc] |
| Compute cache | Up to 75% of RAM; target cache hit rate >= 99% for OLTP | [metrics][me] |
| Scale to zero | Only when maximum <= 32 CU; never with HA | [scale-to-zero][sz] |
| HA | 1 primary + 1 to 3 secondaries; `group` min = max = total computes | [high-availability][ha] |
| Fixed computes >= 80 CU | Shared buffers at 75% of RAM (`SHOW shared_buffers`) | [blog][bl] |


## Connection limits

Direct connections by size ([manage-computes][mc]): 0.5 CU 105; 1 CU 218; 2 CU 443; 4 CU 894; 8 CU 1,795; 12 CU 2,696; 16 CU 3,597; 24 CU and above 3,993.

| Fact | Value | Source |
|---|---|---|
| Autoscaling compute | Limit of the smaller of maximum CU and 8 x minimum CU | [manage-computes][mc] |
| `SHOW max_connections` | Includes reserved connections, so reads higher than the table | [manage-computes][mc] |
| Pooler clients | Up to 10,000 client connections | [connection-pooling][cp] |
| Pooler pool size | About 90% of `max_connections`, per (database, user) pair | [connection-pooling][cp] |
| Pooler prepared statements | Protocol-level, 1,000 per client | [connection-pooling][cp] |
| Sync pipeline | Up to 16 connections each | [sync-tables][st] |


## Timeouts

| Fact | Value | Source |
|---|---|---|
| OAuth database token | 5 to 60 minutes, default 60; checked only at login | [authentication][au] |
| Idle connection | May be closed after 24 hours | [authentication][au] |
| Connection lifetime | May be closed after 3 days | [authentication][au] |
| Pooler queue wait | 2 minutes, then a timeout error | [connection-pooling][cp] |
| Scale to zero timeout | 60 seconds to 7 days, default 24 hours | [scale-to-zero][sz] |
| Restore window | 2 to 30 days, default 7 | [point-in-time-restore][pitr] |
| Branch expiry | At most 30 days out | [manage-branches][mb] |
| Deleted project | Recoverable 7 days; ID reserved | [manage-projects][mp] |
| Planned updates | Few-second restart in the chosen window, at least every 28 days | [updates][up] |


[mc]: https://docs.databricks.com/aws/en/oltp/projects/manage-computes
[me]: https://docs.databricks.com/aws/en/oltp/projects/metrics
[sz]: https://docs.databricks.com/aws/en/oltp/projects/scale-to-zero
[ha]: https://docs.databricks.com/aws/en/oltp/projects/high-availability
[bl]: https://www.databricks.com/blog/improving-lakebase-postgres-compute-cache
[cp]: https://docs.databricks.com/aws/en/oltp/projects/connection-pooling
[st]: https://docs.databricks.com/aws/en/oltp/projects/sync-tables
[mp]: https://docs.databricks.com/aws/en/oltp/projects/manage-projects
[au]: https://docs.databricks.com/aws/en/oltp/projects/authentication
[pitr]: https://docs.databricks.com/aws/en/oltp/projects/point-in-time-restore
[mb]: https://docs.databricks.com/aws/en/oltp/projects/manage-branches
[up]: https://docs.databricks.com/aws/en/oltp/projects/updates
