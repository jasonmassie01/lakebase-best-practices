# Data API

Load when: exposing Lakebase tables over the PostgREST-compatible Data API. Related: `security.md` (row-level security), `connections-auth.md`.

| ID | Rule | Check | Source |
|---|---|---|---|
| API-1 | Call the Data API as a dedicated identity (a service principal is recommended) with its own Postgres role. Never the project owner: the API's `authenticator` role cannot assume a role with elevated privileges. | Identity in the bearer token; `GRANT "<identity>" TO authenticator` | [data-api][da] |
| API-2 | Rec: expose a dedicated schema of views or tables meant for the API, not application tables directly. Only `public` is exposed by default; exposing a schema still requires USAGE and table grants for the calling role. | Advanced settings > Exposed schemas | [data-api][da] |
| API-3 | Set CORS allowed origins and a maximum row count before production. Both defaults are open: empty origins allows any domain, and empty maximum rows means no limit. | Advanced settings | [data-api][da] |
| API-4 | Enabling row-level security makes all rows inaccessible until a policy exists (owners and BYPASSRLS roles excepted). Write and test policies as the API role first. | Policies on every exposed table | [data-api][da] |
| API-5 | Requests to the API URL run on the primary. To offload reads, call a read replica's Data API URL; it is read-only (writes fail with HTTP 405). The `-ro` host of a high availability endpoint does not serve the Data API. | Client routing | [data-api][da] |

## Notes

- Each calling identity needs a Postgres role created with SQL (`databricks_create_role`) and granted to `authenticator`. A role added through the Add role UI cannot be granted to it.
- Views over protected tables: see SEC-8 (`security_invoker`).
- Enable the Data API before adding read replicas.
- Release status and cloud availability: `facts-versions-status.md` > Release status.

[da]: https://docs.databricks.com/aws/en/oltp/projects/data-api
