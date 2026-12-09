# Lakebase facts: project limits, sync limits, regions and known doc disagreements

Load when: the answer needs one of these values and the rule you are using does not state it. Verified on 2026-12-08 against public docs. Live values win: check the running system or the linked page. Azure pages mirror these under `learn.microsoft.com/en-us/azure/databricks/oltp/projects/`.

## Project limits

Source: [manage-projects][mp]. Per workspace: 1,000 projects. Per project: 500 branches, 20 concurrently active computes, 3 root branches, 1 protected branch, 10 manual snapshots. Per branch: 6 read replicas, 500 roles, 500 databases. Storage quota per branch: adjustable on request.


## Sync limits

| Fact | Value | Source |
|---|---|---|
| Synced tables per source table | 20 | [sync-tables][st] |
| Recommended size if refreshed | Under 1 TB | [sync-tables][st] |
| Throughput | About 150 rows/s per CU incremental; up to 2,000 rows/s per CU Snapshot | [sync-tables][st] |
| Index build on a synced table | A build over 20 minutes fails a waiting sync | [sync-tables][st] |
| Vector column dimensions | 1 to 16,000 | [sync-tables][st] |
| Change Data Feed flush | About every 15 seconds | [lakebase-cdf][cdf] |
| Migration service | 500 GB per source database; 1 to 10 databases per migration | [migrations][mig] |


## Regions

A project is created in the workspace region and cannot move. Lists change; confirm on [manage-projects][mp] or its Azure page.

- AWS: us-east-1, us-east-2, us-west-2, ca-central-1, sa-east-1, eu-central-1, eu-west-1, eu-west-2, eu-west-3, ap-south-1, ap-southeast-1, ap-southeast-2, ap-southeast-3, ap-northeast-1, ap-northeast-2.
- Azure: eastus, eastus2, centralus, northcentralus, southcentralus, westus, westus2, westus3, westcentralus, canadacentral, canadaeast, brazilsouth, northeurope, uksouth, westeurope, francecentral, germanywestcentral, swedencentral, switzerlandnorth, uaenorth, southafricanorth, australiaeast, australiasoutheast, centralindia, jioindiawest, southeastasia, eastasia, japaneast, koreacentral.
- The migration service skips some regions; see [migrations][mig].


## Doc disagreements

Check live when a decision depends on one of these:

- Direct connections at 8 CU and 16 CU: 1,795 and 3,597 ([manage-computes][mc]) versus 1,678 and 3,357 ([connection-pooling][cp]).
- Postgres logs: "not supported" (compatibility page) versus `system.lakebase.postgres_logs` (telemetry reference).
- Default compute size of a new project: two values on [manage-projects][mp]. Read the endpoint.
- New branch gets an endpoint automatically: bundle docs say no; Terraform and CLI docs say yes.
- Branch deletion: soft delete (Terraform docs) versus permanent ([manage-branches][mb]).

[mc]: https://docs.databricks.com/aws/en/oltp/projects/manage-computes
[cp]: https://docs.databricks.com/aws/en/oltp/projects/connection-pooling
[st]: https://docs.databricks.com/aws/en/oltp/projects/sync-tables
[cdf]: https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf
[mig]: https://docs.databricks.com/aws/en/oltp/projects/migrations
[mp]: https://docs.databricks.com/aws/en/oltp/projects/manage-projects
[mb]: https://docs.databricks.com/aws/en/oltp/projects/manage-branches
