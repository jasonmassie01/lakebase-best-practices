# Python connection pool with per-connection OAuth token

Implements: CONN-3, CONN-4, CONN-5, CONN-7, CONN-8, CONN-28. Minimum versions: see `facts-versions-status.md` > Minimum versions (databricks-sdk with `postgres.generate_database_credential`), `psycopg[binary,pool]` 3.2. Verified against: https://docs.databricks.com/aws/en/oltp/projects/external-apps-connect

```python
import os

import psycopg
from databricks.sdk import WorkspaceClient
from psycopg_pool import ConnectionPool

# Service principal auth from DATABRICKS_HOST / DATABRICKS_CLIENT_ID / DATABRICKS_CLIENT_SECRET.
# In a Databricks App, WorkspaceClient() picks up the app's identity.
w = WorkspaceClient()
ENDPOINT = os.environ["ENDPOINT_NAME"]  # projects/<p>/branches/<b>/endpoints/<e>


class OAuthConnection(psycopg.Connection):
    """Fetch a fresh database credential for every new physical connection."""

    @classmethod
    def connect(cls, conninfo="", **kwargs):
        cred = w.postgres.generate_database_credential(endpoint=ENDPOINT)
        kwargs["password"] = cred.token
        return super().connect(conninfo, **kwargs)


conninfo = (
    f"host={os.environ['PGHOST']} port={os.environ.get('PGPORT', '5432')} "
    f"dbname={os.environ['PGDATABASE']} user={os.environ['PGUSER']} "
    "sslmode=require connect_timeout=15 application_name=orders-api "
    "keepalives=1 keepalives_idle=30 keepalives_interval=10 keepalives_count=3"
)

pool = ConnectionPool(
    conninfo=conninfo,
    connection_class=OAuthConnection,
    min_size=1,
    max_size=10,                  # from the connection budget (CONN-16)
    max_lifetime=45 * 60,         # recycle before the 60-minute token expires
    max_idle=15 * 60,
    timeout=30,                   # wait for a free connection, then fail fast
    check=ConnectionPool.check_connection,  # test before use; replace closed ones
    reconnect_timeout=300,        # keeps retrying with backoff after an outage
    open=True,
)

with pool.connection() as conn:   # commits or rolls back, then returns it
    print(conn.execute("SELECT current_user, current_database()").fetchone())
```

SQLAlchemy variant: same rule, a fresh token per new physical connection.

```python
from sqlalchemy import create_engine, event

engine = create_engine(
    f"postgresql+psycopg://{os.environ['PGUSER']}:@{os.environ['PGHOST']}:5432/"
    f"{os.environ['PGDATABASE']}?sslmode=require&connect_timeout=15",
    pool_size=10, max_overflow=0,
    pool_recycle=45 * 60,         # CONN-4
    pool_pre_ping=True,           # CONN-7
)


@event.listens_for(engine, "do_connect")
def provide_token(dialect, conn_rec, cargs, cparams):
    cparams["password"] = w.postgres.generate_database_credential(endpoint=ENDPOINT).token
```

Notes:

- `PGUSER` is the service principal's client ID (or the user's email). `PGHOST` comes from the Connect dialog or endpoint status (CONN-13).
- Do not pass `w.config.token` or any workspace token as the password (CONN-5).
- For the built-in pooler, use the `-pooler` host and keep `max_size` small (CONN-29); avoid session `SET` (CONN-22).
- Wrap calls in retry with jittered backoff for connection errors (CONN-25); the first connection after scale to zero is slower (CONN-26).
