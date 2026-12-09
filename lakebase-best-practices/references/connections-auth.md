# Connections: authentication

Load when: choosing how a client authenticates, writing token or pool code, or a login fails. Related: `connections-pooling.md` (limits, pooler, reconnects), `security.md` (grants), `examples/pool-*.md`.

| ID | Rule | Check | Source |
|---|---|---|---|
| CONN-1 | Prefer OAuth. Order of preference: Databricks Apps resource binding; service principal with the Databricks SDK; REST token exchange for languages without an SDK; native Postgres password only for tools that cannot rotate a token hourly. | Auth method of each client | [authentication][auth] |
| CONN-2 | A database token lasts at most 60 minutes and is checked only at login. Open connections stay open after it expires; the next new connection needs a valid token. | Where the password value comes from | [authentication][auth] |
| CONN-3 | Fetch a fresh token for every new physical connection, inside the pool's connect hook. Never fetch once at startup and reuse it. | Pool code: token call sits in the connect path | [external-apps-connect][ext] |
| CONN-4 | Recycle pooled connections at 45 minutes so no reconnect path depends on an expired token. | Pool max lifetime setting | [external-apps-connect][ext] |
| CONN-5 | The Postgres password is the token from the database credential API (`generate_database_credential`, `POST /api/2.0/postgres/credentials`). A workspace OAuth token or personal access token is not a database password. | The call that produces the password | [authentication][auth] |
| CONN-6 | A service principal needs the "Workspace access" entitlement, or credential generation fails with "API is disabled for users without workspace-access entitlement". | Service principal configuration | [external-apps-connect][ext] |
| CONN-13 | Copy host names from the Connect dialog or the endpoint status. Do not build them from a pattern; primary, read-only and pooler hosts differ. | Source of each host name | [connection-pooling][pool] |
| CONN-15 | Databricks Apps inject `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGSSLMODE` and `PGAPPNAME`, not a password. The app mints its own token (CONN-3). The variables describe only the first database resource. | App code and resource list | [databricks-apps/lakebase][apps] |
| CONN-30 | A database token can reach every project and database the identity has access to in the workspace, whatever endpoint was named in the request. Use one service principal per application and grant it only what it needs. | Service principal permissions and Postgres grants | [external-apps-manual-api][api] |
| CONN-31 | Decide password login on purpose and record it. It is off by default on new projects; existing projects keep their earlier setting. There is a project setting and a per-endpoint setting. Disabling it blocks password roles but does not delete them. | Project settings > Database connections; compute settings > Database connections | [manage-roles][roles] |
| CONN-32 | If passwords are on: one role per tool, least privilege, password in a secret manager, rotation on a schedule. Passwords never expire on their own. | Password roles and where their secrets live | [authentication][auth] |
| CONN-33 | Rec: for local development, mint a token per session with the CLI or SDK. Do not paste tokens into config files or commit them. | Repository and `.env` scan | Recommendation |
| CONN-34 | The role a client connects as must exist in that branch and database, with grants. Role state is per branch: a role created on production after a branch was cut is not on that branch. An OAuth identity also needs a matching Postgres role; a project permission alone does not create one. | `SELECT rolname FROM pg_roles` on the target branch | [manage-roles][roles] |

## Token facts

- Lifetime: see `facts-compute-connections.md` > Timeouts. The credential request accepts a shorter lifetime; one hour is the default and the maximum.
- Tokens are workspace-scoped. A token from another workspace cannot log in.
- Both the workspace OAuth token and the database credential expire, so code that uses the REST exchange refreshes both (see `examples/pool-node.md`).
- The service principal's OAuth secret is long-lived (lifetime set at creation). Store it in a secret manager and rotate it; it is the root credential for the application.
- SDK versions that include the credential call: see `facts-versions-status.md` > Minimum versions.

## Login failure triage

| Error or symptom | Cause | Fix |
|---|---|---|
| `password authentication failed` about an hour after start | Token fetched once, or pool lifetime over 60 minutes | CONN-3, CONN-4 |
| `password authentication failed` from the first attempt with OAuth | Workspace token used as the password, or token from another workspace | CONN-5 |
| "API is disabled for users without workspace-access entitlement" | Entitlement missing on the service principal | CONN-6 |
| `role "..." does not exist` | No Postgres role for the identity on this branch or database | CONN-34 |
| "This OAuth login is not supported with pooled connections" | Group role, workspace token or table-permission token through the pooler | CONN-11 in `connections-pooling.md` |
| Password role cannot log in | Password connections disabled on the project or endpoint | CONN-31 |
| `permission denied` after a successful login | Role exists but has no grants | SEC-4 in `security.md` |

[auth]: https://docs.databricks.com/aws/en/oltp/projects/authentication
[ext]: https://docs.databricks.com/aws/en/oltp/projects/external-apps-connect
[api]: https://docs.databricks.com/aws/en/oltp/projects/external-apps-manual-api
[pool]: https://docs.databricks.com/aws/en/oltp/projects/connection-pooling
[roles]: https://docs.databricks.com/aws/en/oltp/projects/manage-roles
[apps]: https://docs.databricks.com/aws/en/dev-tools/databricks-apps/lakebase
