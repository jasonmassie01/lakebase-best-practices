# Terraform for Lakebase

Load when: writing or reviewing `databricks_postgres_*` Terraform. Related: `branching-and-cicd.md`, `availability-and-recovery.md`, `examples/terraform-project.md`.

| ID | Rule | Check | Source |
|---|---|---|---|
| TF-1 | Pin the provider to the release that made the Lakebase resources GA, or later (see facts-versions-status.md > Minimum versions). The docs quickstart pins `~> 1.0`, which is too loose. Release stage varies by resource, so check the badge on each one. | `required_providers` constraint | [release-notes](https://docs.databricks.com/aws/en/release-notes/lakebase/) |
| TF-2 | Never leave the root `spec` null. For an existing resource use `spec = {}` at minimum; prefer a complete spec. Use `null` only for unused optional maps, lists and nested objects. | Every `databricks_postgres_*` block | [postgres_project](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_project) |
| TF-3 | Adopt implicitly created resources with `replace_existing = true`: the `production` branch, the `primary` endpoint, the `databricks-postgres` database and the owner role. The argument exists on branch, endpoint, database and role, not on project. | Those four blocks | [postgres_branch](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_branch) |
| TF-4 | Protect production twice: `is_protected = true` in the branch spec, and `lifecycle { prevent_destroy = true }` on the project and branch. Deleting the whole resource block also removes `prevent_destroy`. | Production project and branch | [postgres_project](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_project) |
| TF-5 | Set branch expiry with a fixed UTC `expire_time` ending in `Z`. A relative `ttl` is recalculated on every apply and silently extends the branch. `ttl`, `expire_time` and `no_expiry` are mutually exclusive. | Branch spec | [postgres_branch](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_branch) |
| TF-6 | Removing an adopted database or role from configuration deletes the real object and its data on apply. To stop managing it without deleting, use `terraform state rm`. | Plan output before apply | [postgres_database](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_database) |
| TF-7 | `membership_roles` is a full replacement. A non-null role spec that omits it removes every membership. List each membership you intend to keep. | Role blocks | [postgres_role](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_role) |
| TF-8 | Set HA on the project with `initial_endpoint_spec` (creation only), or on the endpoint with `group` and `no_suspension = true`. `group.min` must equal `group.max`, and both count the primary. Project `default_endpoint_settings` has no HA field. | Endpoint and project blocks | [postgres_endpoint](https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_endpoint) |
| TF-9 | Read current values from `status`, not `spec`. Wrap data source reads in `try(..., null)`. | Outputs and references | [automate-with-terraform](https://docs.databricks.com/aws/en/oltp/projects/automate-with-terraform) |
| TF-10 | A project with a protected branch cannot be destroyed. Teardown is two steps: apply with protection off, then destroy. Wire a variable into `is_protected` for this; it is not a provider argument. | Destroy runbook | [terraform-typical-project](https://docs.databricks.com/aws/en/oltp/projects/terraform-typical-project) |
| TF-11 | Use shared remote state whenever more than one person or pipeline applies the same resources. | Backend block | [terraform-state-and-drift](https://docs.databricks.com/aws/en/oltp/projects/terraform-state-and-drift) |

## Pitfalls to check in review

- **Durations:** whole seconds only, for example `"604800s"`. Fractional durations cause a provider inconsistency error.
- **Fields Terraform cannot clear:** project `display_name`, `custom_tags`, `budget_policy_id` and `pg_settings`. Removing them from `spec` keeps the old value.
- **Imports:** omit `pg_version` on an imported project, and `source_branch`, `source_branch_lsn` and `source_branch_time` on an imported branch.
- **Deletion:** a destroyed project is soft-deleted and its ID stays reserved (see facts-compute-connections.md > Timeouts). `purge_on_delete = true` on the project or branch deletes permanently.
- **Drift:** after a provider upgrade, an in-place update on the first plan can be expected. Review it against the intended spec before applying.
- **Permissions:** `databricks_permissions` takes the bare project ID from `status.project_id`, not the resource `name`.
- **Apps:** an app resource binding takes the database resource `name` (the full path), not the Postgres database name.
- **Not in Terraform:** the one-time Postgres migration service.
