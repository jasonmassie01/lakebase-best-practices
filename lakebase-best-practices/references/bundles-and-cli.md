# Bundles, CLI and SDK automation

Load when: writing or reviewing Declarative Automation Bundles (`databricks.yml`) or CLI/SDK scripts for Lakebase. Related: `branching-and-cicd.md`, `terraform.md`. For command syntax use the `databricks-lakebase` skill.

| ID | Rule | Check | Source |
|---|---|---|---|
| DAB-1 | Bundle support for Lakebase resources is Beta. Say so when recommending it, and prefer Terraform where a GA path is required. | facts-versions-status.md > Release status | [manage-with-bundles](https://docs.databricks.com/aws/en/oltp/projects/manage-with-bundles) |
| DAB-2 | Use `postgres_projects`, `postgres_branches`, `postgres_endpoints` and the other `postgres_*` keys for new work. Legacy `database_instances` automation keeps working, but new instances are created as Lakebase projects. | Resource keys in `databricks.yml` | [manage-with-bundles](https://docs.databricks.com/aws/en/oltp/projects/manage-with-bundles) |
| DAB-3 | Check the CLI version gate for each resource key before deploying (see facts-versions-status.md > Minimum versions). Catalogs and synced tables need a newer CLI than projects, branches and endpoints. | `databricks -v` in CI | [bundles/resources](https://docs.databricks.com/aws/en/dev-tools/bundles/resources) |
| DAB-4 | `bundle destroy` soft-deletes the project and has no purge option. A permanent delete is a separate `delete-project --purge` call, and it does not update the bundle's deployment state. | Teardown script | [manage-with-bundles](https://docs.databricks.com/aws/en/oltp/projects/manage-with-bundles) |
| DAB-5 | Bind an app to a database with the full database resource name plus the branch, not the Postgres database name. | `apps.<name>.resources[].postgres` | [bundles/resources](https://docs.databricks.com/aws/en/dev-tools/bundles/resources) |
| CLI-1 | Create, update and delete are long-running operations. Let the command wait (the default), or pass `--no-wait` and poll the operation until done before the next step. | Scripts and SDK calls (`.wait()`) | [cli](https://docs.databricks.com/aws/en/oltp/projects/cli) |
| CLI-2 | Every update needs an update mask that names each changed field. Fields not in the mask are ignored, even if they are in the body. Fields are written under `spec` and read back under `status`. | Update calls | [cli](https://docs.databricks.com/aws/en/oltp/projects/cli) |
| CLI-3 | Creating a branch requires an expiry choice: a TTL, an expiry time, or an explicit no-expiry. Choose a TTL for anything that is not production. | Branch creation calls | [manage-branches](https://docs.databricks.com/aws/en/oltp/projects/manage-branches) |

## Pitfalls to check in review

- **Endpoints on new branches:** the bundle guide says additional branches need their endpoints defined explicitly, while the Terraform and CLI guides describe a primary endpoint being created with the branch. Declare the endpoint in the bundle, and in scripts check for one before connecting (CI-2).
- **Soft-deleted IDs:** a deploy that recreates a project with the ID of a soft-deleted one fails until it is recovered, purged or the retention ends (see facts-compute-connections.md > Timeouts).
- **Production safety:** add `lifecycle: prevent_destroy: true` to the production project in the bundle.
- **Snapshot schedules** in bundles need the direct deployment engine.
- **Local CLI age:** newer flags and commands are missing from old CLIs. If a documented command is not found, check the installed version before changing the approach.
- **Credentials in scripts:** generate a database credential per run and keep it out of logs. See `connections-auth.md`.
