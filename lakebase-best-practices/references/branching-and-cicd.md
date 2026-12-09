# Branching, CI/CD and schema migrations

Load when: planning environments, branches, pull-request databases or schema promotion. Related: `connections-pooling.md` (CONN-12), `terraform.md`, `examples/cicd-branch-per-pr.md`.

| ID | Rule | Check | Source |
|---|---|---|---|
| BR-1 | Branches are copy-on-write and appear instantly whatever the database size. Use them for tests, previews, migration rehearsal and risky changes instead of copying data. | Environment plan | [branches](https://docs.databricks.com/aws/en/oltp/projects/branches) |
| BR-2 | Give every non-production branch an expiry. An expiring branch is billed only for the data that changes on it. A branch with no expiry is billed for its full data size. | Branch list: expiry per branch | [branches](https://docs.databricks.com/aws/en/oltp/projects/branches) |
| BR-3 | Expiry has a maximum (see facts-compute-connections.md > Timeouts) and can be extended before it lapses. Protected branches, default branches and branches with children cannot expire, and an expiring branch cannot have children. Expired branches are deleted permanently. | TTL values and branch tree | [manage-branches](https://docs.databricks.com/aws/en/oltp/projects/manage-branches) |
| BR-4 | There is no merge. Reset only goes parent to child. Promote a schema change by running the same migration on the parent. | Release process | [branches](https://docs.databricks.com/aws/en/oltp/projects/branches) |
| BR-5 | Reset is a complete overwrite of the branch from its parent, not a refresh. It interrupts connections, and it is blocked when the branch has children. Root branches cannot be reset. Confirm before running it. | Before any reset | [manage-branches](https://docs.databricks.com/aws/en/oltp/projects/manage-branches) |
| BR-6 | A project supports one protected branch. Spend it on production. | Protection plan | [protected-branches](https://docs.databricks.com/aws/en/oltp/projects/protected-branches) |
| BR-7 | A branch contains the parent's data, including sensitive data. Rec: restrict who can connect to branches of production, or mask sensitive columns on the branch before sharing it. | Access to non-production branches | Recommendation |
| BR-8 | Protect the production branch. It then cannot be deleted or reset, its project and computes cannot be deleted, it is not archived for inactivity, and its data is prioritized in the storage cache. | Branch `is_protected` | [protected-branches](https://docs.databricks.com/aws/en/oltp/projects/protected-branches) |
| BR-9 | Branches created from a protected branch get new passwords for their Postgres roles. Clients that use password login on the child need the new passwords; OAuth clients are unaffected. | Password roles on child branches | [protected-branches](https://docs.databricks.com/aws/en/oltp/projects/protected-branches) |
| CI-1 | Rec: create one expiring branch per pull request from production, on a small compute with scale to zero on. Delete it when the pull request closes; the expiry is the safety net. | Pipeline definition | Recommendation |
| CI-2 | Rec: before connecting, have the pipeline check that the new branch has a read-write endpoint and create one if it does not. Public guides disagree on whether it is created automatically. | Pipeline step | Recommendation |
| CI-3 | Rec: keep migrations versioned and idempotent, run them with one tool, as a dedicated migration role, over a direct connection. | Migration tool configuration | Recommendation |
| CI-4 | Rec: use expand-and-contract for changes that would break the running application: add the new shape, deploy code that works with both, then remove the old shape in a later release. | Migration content | Recommendation |
| CI-5 | Rec: name branches by purpose (`ci-pr-<n>`, `dev-<name>`, `staging`) and set expiry by purpose: hours for CI, days for development, none for production. | Naming and TTL conventions | Recommendation |

## Facts to keep in mind

- Roles and databases are copied at the branch point. After that, role state is independent per branch (see `security.md`).
- A branch with children cannot be deleted. Delete children first.
- A database on a child branch cannot be registered in Unity Catalog separately from its parent's registration (see `sync-out-of-lakebase.md`).
- Point-in-time restore creates a new branch; it does not rewind the existing one (see `availability-and-recovery.md`).
- Limits on branches and concurrently active computes: facts-limits-regions.md > Project limits. Many open pull requests can reach the active-compute limit, which is why CI computes should scale to zero.

## Promotion flow (Rec)

1. Open a pull request with a migration file.
2. Pipeline creates the branch, applies all pending migrations, runs tests against it.
3. Review the schema difference between the branch and production.
4. On merge of the pull request, the same migration runs on staging (if any), then production.
5. Never edit the production schema by hand; a hand edit makes the next branch-based test unrepresentative.
