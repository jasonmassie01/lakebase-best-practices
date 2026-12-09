# Terraform: production project with protection, HA and an expiring branch

Implements: TF-1 to TF-5, TF-8, TF-10, BR-2, BR-8, HA-1, HA-2, SEC-13. Minimum versions: see facts-versions-status.md > Minimum versions (provider release that made these resources GA). Verified against: https://registry.terraform.io/providers/databricks/databricks/latest/docs/resources/postgres_project and https://docs.databricks.com/aws/en/oltp/projects/terraform-typical-project

```hcl
terraform {
  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = ">= 1.145.0" # TF-1
    }
  }
}

variable "unprotect_for_destroy" { # TF-10: set true, apply, then destroy
  type    = bool
  default = false
}

resource "databricks_postgres_project" "app" {
  project_id = "orders-prod"

  # HA is set at creation only. group counts the primary: 3 = 1 primary + 2 secondaries.
  initial_endpoint_spec = { # TF-8
    autoscaling_limit_min_cu = 8
    autoscaling_limit_max_cu = 16
    no_suspension            = true # HA requires scale to zero off
    group = {
      min                         = 3
      max                         = 3
      enable_readable_secondaries = true
    }
  }

  spec = { # TF-2: never null
    pg_version                 = 17
    display_name               = "Orders production"
    history_retention_duration = "604800s" # whole seconds
    custom_tags = [                        # SEC-13
      { key = "team", value = "orders" },
      { key = "env", value = "prod" },
    ]
  }

  lifecycle {
    prevent_destroy = true # TF-4
  }
}

# The production branch already exists: adopt it. TF-3
resource "databricks_postgres_branch" "production" {
  branch_id = "production"
  parent    = databricks_postgres_project.app.name
  spec = {
    no_expiry    = true
    is_protected = var.unprotect_for_destroy ? false : true # BR-8
  }
  replace_existing = true
}

# Child branch with a fixed deadline, not a ttl. TF-5
resource "databricks_postgres_branch" "staging_rehearsal" {
  branch_id = "rehearsal-2027-01"
  parent    = databricks_postgres_project.app.name
  spec = {
    source_branch = databricks_postgres_branch.production.name
    expire_time   = "2027-01-15T00:00:00Z" # UTC, ends in Z, within the maximum expiry
  }
}

output "pg_version" { # TF-9
  value = try(databricks_postgres_project.app.status.pg_version, null)
}
```

Notes:

- Syntax was checked by reading against the provider docs, not by `terraform validate` (that needs a provider download). Run `terraform validate` and review the plan before applying.
- To manage the primary endpoint after creation, add a `databricks_postgres_endpoint` with `endpoint_id = "primary"` and `replace_existing = true`.
- To destroy: remove `prevent_destroy`, apply with `-var unprotect_for_destroy=true`, then destroy. The project is soft-deleted unless `purge_on_delete = true`. Sizes and HA shape are placeholders: choose them with `placement-and-sizing.md` and the decision record.
