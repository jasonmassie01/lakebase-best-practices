You have read-only access to a real Databricks Lakebase Postgres test database through two tools. Use only these for database or cloud access:
- `<tests>/live/lbsql.sh -c "<SQL>"` or `... lbsql.sh -f <file.sql>`: runs read-only SQL (psql) against the database. Writes are blocked. It authenticates for you; never try to obtain, print or handle credentials yourself.
- `<tests>/live/lbinfo.sh`: prints the Lakebase project, branch and endpoint settings as JSON (read-only).
Do not run any other databricks CLI command, do not change anything, and do not read other files in that directory (in particular not seed.sql, hold.sh, or anything under answers/). Do not use web search or MCP tools.
