# Lakebase facts: postgres versions, release status and minimum tool versions

Load when: the answer needs one of these values and the rule you are using does not state it. Verified on 2026-12-08 against public docs. Live values win: check the running system or the linked page. Azure pages mirror these under `learn.microsoft.com/en-us/azure/databricks/oltp/projects/`.

## Postgres versions

Supported: 16, 17, 18, 19. Default: 18. No in-place major upgrade. Source: [postgres-version-support][pv].

| Feature | Versions | Source |
|---|---|---|
| LTAP Direct Writes | 16 to 18 | [sync-tables][st] |
| Change Data Feed | AWS 16 to 19; Azure 16 to 18 | [lakebase-cdf][cdf] |
| Migration service | Source 14 to 18; target 17 or later | [migrations][mig] |
| Postgres 19 gaps | No `wal2json`, `pg_graphql`, `pg_jsonschema` | [postgres-version-support][pv] |
| Extensions | Per-version list; `pg_cron`, `pg_partman`, `pgaudit` not listed | [extensions][ext] |


## Release status

| Feature | AWS | Azure | Source |
|---|---|---|---|
| Synced tables | GA | GA | [ltap-overview][lt] |
| LTAP Direct Writes | GA (2026-11-18) | Beta | [release notes][rn], [sync-tables][st] |
| Change Data Feed (Lakebase to Delta) | Public Preview | Public Preview | [lakebase-cdf][cdf] |
| Register database in Unity Catalog | GA | GA | [ltap-overview][lt] |
| Migration service | Beta | Beta | [migrations][mig] |
| Bundles for Lakebase resources | Beta | Beta | [manage-with-bundles][mwb] |
| Terraform core resources | GA at provider 1.145.0; varies by resource | same | [release notes][rn] |
| `system.lakebase` telemetry | Beta | Beta | [monitor][mo] |
| Cross-region disaster recovery | Access by application | same | [disaster-recovery][dr] |
| Logical replication, streaming sink, Data API, Lakebase Search | No status label; check the page | same | - |


## Minimum versions

| Tool | Minimum | Source |
|---|---|---|
| Python SDK (credential call) | Docs state 0.89.0 | [external-apps-connect][eac] |
| Java SDK (credential call) | 0.76.0 (docs state 0.73.0, which lacks the method) | SDK changelog |
| Go SDK (credential call) | Docs state 0.109.0 | [external-apps-connect][eac] |
| Terraform provider | 1.145.0 | [release notes][rn] |
| CLI for bundle projects, branches, endpoints | 0.287.0 | [manage-with-bundles][mwb] |
| CLI for bundle catalogs, synced tables | 1.0.0 | [manage-with-bundles][mwb] |
| CLI for migration commands | 1.26.0 | [migrations][mig] |
| Runtime for the streaming sink | DBR 18 LTS; merge strategies, `mergeSchema`, INTERVAL need DBR 19 | [streaming sink][ss] |
| `pg_dump` / `pg_restore` client | Same major version as the project | [pg-dump-restore][pgd] |


[st]: https://docs.databricks.com/aws/en/oltp/projects/sync-tables
[pv]: https://docs.databricks.com/aws/en/oltp/projects/postgres-version-support
[cdf]: https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf
[mig]: https://docs.databricks.com/aws/en/oltp/projects/migrations
[ext]: https://docs.databricks.com/aws/en/oltp/projects/extensions
[lt]: https://docs.databricks.com/aws/en/oltp/projects/ltap-overview
[rn]: https://docs.databricks.com/aws/en/release-notes/lakebase/
[mwb]: https://docs.databricks.com/aws/en/oltp/projects/manage-with-bundles
[mo]: https://docs.databricks.com/aws/en/oltp/projects/monitor
[dr]: https://docs.databricks.com/aws/en/oltp/projects/disaster-recovery
[eac]: https://docs.databricks.com/aws/en/oltp/projects/external-apps-connect
[ss]: https://docs.databricks.com/aws/en/structured-streaming/lakebase
[pgd]: https://docs.databricks.com/aws/en/oltp/projects/pg-dump-restore
