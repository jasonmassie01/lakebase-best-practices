# Security and governance

Load when: designing roles and grants, row-level security, network access, audit or compliance. Related: `connections-auth.md` (tokens, password login), `data-api.md`.

| ID | Rule | Check | Source |
|---|---|---|---|
| SEC-1 | Project permissions (CAN CREATE, CAN USE, CAN MANAGE) control platform actions. Postgres roles and grants control data. They do not sync: granting or removing one does not change the other. Offboard in both places. | Project permissions and `pg_roles` side by side | [manage-project-permissions][pp] |
| SEC-2 | Applications connect as a dedicated least-privilege role. Never as the project owner or a member of `databricks_superuser`: those hold BYPASSRLS, CREATEROLE and broad read and write. | `SELECT current_user`; members of `databricks_superuser` | [manage-roles-permissions][mrp] |
| SEC-3 | Rec: use one identity for schema migrations (owns objects) and another for the running application (DML only). | Object owners versus the runtime role | Recommendation |
| SEC-4 | `databricks_create_role()` creates a role with LOGIN only. Grant CONNECT, schema USAGE, table privileges and default privileges as a separate step, in each database. The `databricks_auth` extension is created per database. | `\dp`, `pg_default_acl` | [postgres-roles][pr] |
| SEC-5 | Role state is per branch. Roles, grants and memberships changed on one branch do not reach any other branch, including the parent. | Roles on each branch in use | [manage-roles][mr] |
| SEC-6 | Group role membership is validated only at login. Removing someone from the group does not end their open connections. For immediate revocation, terminate their sessions. Only workspace-level groups are supported. | `pg_stat_activity` after an access change | [postgres-roles][pr] |
| SEC-7 | Row-level security does not bind table owners or roles with BYPASSRLS. Test policies as the application role. Use `FORCE ROW LEVEL SECURITY` when the owner must be bound too. | `relrowsecurity`, `relforcerowsecurity` in `pg_class`; role attributes | [data-api][da] |
| SEC-8 | A view evaluates policies against the view owner unless created with `security_invoker = true`. | `reloptions` of views over protected tables | [data-api][da] |
| SEC-9 | Queries through a Unity Catalog registered catalog reach Postgres as a shared per-database role, not as the end user. Per-user Postgres grants and policies keyed on the user do not apply on that path; Unity Catalog privileges govern it. | Which paths reach each sensitive table | [postgres-roles][pr], [register-uc][uc] |
| SEC-10 | If the workspace uses Private Link, Lakebase requires inbound Private Link. Plan private connectivity for Postgres clients outside the workspace. Check availability for the cloud. | Network design; `facts-versions-status.md` > Release status | [data-protection][dp] |
| SEC-11 | `system.lakebase` telemetry is not an audit log. Managed Postgres audit logging (pgaudit, fixed configuration) is delivered to `system.access.audit` only with the compliance security profile and HIPAA. | Audit requirement against the workspace's profile | [hipaa-audit-logging][hal], [monitor][mon] |
| SEC-12 | For regulated data, confirm the workspace's compliance security profile and standard, that Lakebase is available under it in the region, and that every feature in use is permitted. Preview and Beta features need an explicit check. | Data classification; compliance pages | [data-protection][dp] |
| SEC-13 | Tag projects (custom tags appear in `system.billing.usage`) and attach a budget policy. Updating tags through the API replaces the whole list. | Project settings | [manage-projects][mp] |

## Notes

- Renaming a Databricks user or group breaks its role and grants: drop the role, recreate it with the new name, and reapply grants. Service principal roles are named by client ID.
- Native passwords are stored as SCRAM-SHA-256 verifiers. Whether password login is allowed at all is CONN-31.
- Encryption at rest with a customer-managed key is available; all connections require TLS.
- Branches copy roles and data. Children of a protected branch get new role passwords (BR-9 in `branching-and-cicd.md`).

## Snippets

SEC-4, a runtime role for a service principal (run on a direct connection, in the application database):

```sql
CREATE EXTENSION IF NOT EXISTS databricks_auth;
SELECT databricks_create_role('<client-id>', 'SERVICE_PRINCIPAL');
GRANT CONNECT ON DATABASE app_db TO "<client-id>";
GRANT USAGE ON SCHEMA app TO "<client-id>";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app TO "<client-id>";
ALTER DEFAULT PRIVILEGES FOR ROLE migrator IN SCHEMA app
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO "<client-id>";
```

SEC-7 and SEC-8:

```sql
ALTER TABLE app.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.orders FORCE ROW LEVEL SECURITY;
CREATE VIEW app.my_orders WITH (security_invoker = true) AS SELECT * FROM app.orders;
```

SEC-2, who can bypass policies:

```sql
SELECT rolname, rolbypassrls, rolcreaterole FROM pg_roles
WHERE rolbypassrls OR pg_has_role(rolname, 'databricks_superuser', 'member');
```

[pp]: https://docs.databricks.com/aws/en/oltp/projects/manage-project-permissions
[mrp]: https://docs.databricks.com/aws/en/oltp/projects/manage-roles-permissions
[pr]: https://docs.databricks.com/aws/en/oltp/projects/postgres-roles
[mr]: https://docs.databricks.com/aws/en/oltp/projects/manage-roles
[da]: https://docs.databricks.com/aws/en/oltp/projects/data-api
[uc]: https://docs.databricks.com/aws/en/oltp/projects/register-uc
[dp]: https://docs.databricks.com/aws/en/oltp/projects/data-protection
[hal]: https://docs.databricks.com/aws/en/oltp/projects/hipaa-audit-logging
[mon]: https://docs.databricks.com/aws/en/oltp/projects/monitor
[mp]: https://docs.databricks.com/aws/en/oltp/projects/manage-projects
