# Cost

Load when: estimating, reducing or explaining Lakebase cost. Related: `placement-and-sizing.md`, `branching-and-cicd.md`, `availability-and-recovery.md`. Never quote a rate from memory.

| ID | Rule | Check | Source |
|---|---|---|---|
| COST-1 | Compute bills by CU-hour for each running compute. Every HA secondary and every read replica is its own compute. | Compute inventory per project | [pricing](https://www.databricks.com/product/pricing/lakebase) |
| COST-2 | Right-size the minimum CU first. It is the floor paid for every hour the compute runs. | Minimum CU against working-set and cache metrics (SIZE-1, SIZE-2) | [manage-computes](https://docs.databricks.com/aws/en/oltp/projects/manage-computes) |
| COST-3 | Turn scale to zero on for non-production computes. A compute with scale to zero off for more than 24 consecutive hours is billed at the lower Always-On rate for its minimum size, automatically. Usage above the minimum bills at the autoscaling rate. | Endpoint suspension settings | [pricing](https://www.databricks.com/product/pricing/lakebase) |
| COST-4 | Expire branches. A branch with no expiry bills for its full data size; an expiring branch bills only for changed data. | Branches with no expiry (BR-2) | [branches](https://docs.databricks.com/aws/en/oltp/projects/branches) |
| COST-5 | The restore window is billed as history storage and grows with write volume and window length. Set it to the real recovery requirement, not the maximum. | Restore window against requirement (REC-1) | [point-in-time-restore](https://docs.databricks.com/aws/en/oltp/projects/point-in-time-restore) |
| COST-6 | Snapshot storage is billed. Manual snapshots are full copies. Delete unneeded ones and set an expiry on schedules. | Snapshot list and schedule expiry | [snapshots](https://docs.databricks.com/aws/en/oltp/projects/snapshots) |
| COST-7 | Use the cheapest sync mode that meets the freshness target, and delete sync pipelines and online stores that are no longer read. Continuous pipelines run all the time. | Sync inventory against consumers (SYNC-1, SYNC-15) | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| COST-8 | Attribute cost with project `custom_tags` and a budget policy. Tags appear in `system.billing.usage`. | Tag coverage across projects | [manage-projects](https://docs.databricks.com/aws/en/oltp/projects/manage-projects) |
| COST-9 | Take every rate from the public pricing page for the user's cloud and region. Do not estimate a bill without stating the rate source and date. | Source of any number in the answer | [pricing](https://www.databricks.com/product/pricing/lakebase) |

## What is billed

- Compute: CU-hours per compute, primary, secondaries and replicas.
- Storage: database data, restore history, snapshots. Storage keeps billing while compute is suspended.
- Sync pipelines: each synced table runs a serverless pipeline, billed for the DBUs it uses, separately from the database.
- Data transfer and private connectivity, where they apply.

## Review an unexpected bill

1. Which line grew: compute, data storage, history storage, snapshots or pipelines? Use `system.billing.usage` filtered by the project's tags (COST-8).
2. Compute grew: check for new replicas or HA secondaries (COST-1), a raised minimum CU (COST-2), scale to zero turned off on non-production (COST-3), or branches whose computes never suspend.
3. Data storage grew faster than the data: look for branches with no expiry (COST-4), a full refresh holding two copies (SYNC-6), and bloat from long transactions (SCH-7).
4. History storage grew: check the restore window (COST-5) and heavy update or delete workloads, which add history without adding data.
5. Snapshot storage grew: check manual snapshots and schedules without expiry (COST-6).
6. Pipelines grew: check for continuous pipelines that could be triggered, and pipelines whose tables nobody reads (COST-7).
7. State what changed, the rule that applies, and the setting to change. Confirm before deleting anything.
