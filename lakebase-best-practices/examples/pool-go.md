# Go connection pool (pgxpool) with per-connection OAuth token

Implements: CONN-3, CONN-4, CONN-5, CONN-7, CONN-8, CONN-28. Minimum versions: see `facts-versions-status.md` > Minimum versions (databricks-sdk-go with `GenerateDatabaseCredential`), pgx v5. Verified against: https://docs.databricks.com/aws/en/oltp/projects/external-apps-connect

```go
package db

import (
	"context"
	"fmt"
	"os"
	"time"

	"github.com/databricks/databricks-sdk-go"
	"github.com/databricks/databricks-sdk-go/service/postgres"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// NewPool returns a pool that fetches a fresh database credential for every
// new physical connection.
func NewPool(ctx context.Context) (*pgxpool.Pool, error) {
	// Service principal auth from DATABRICKS_HOST / _CLIENT_ID / _CLIENT_SECRET.
	w, err := databricks.NewWorkspaceClient()
	if err != nil {
		return nil, err
	}
	endpoint := os.Getenv("ENDPOINT_NAME") // projects/<p>/branches/<b>/endpoints/<e>

	connStr := fmt.Sprintf(
		"host=%s port=5432 dbname=%s user=%s sslmode=require connect_timeout=15 application_name=orders-api",
		os.Getenv("PGHOST"), os.Getenv("PGDATABASE"), os.Getenv("PGUSER"))
	cfg, err := pgxpool.ParseConfig(connStr)
	if err != nil {
		return nil, err
	}

	cfg.MaxConns = 10 // from the connection budget (CONN-16)
	cfg.MinConns = 1
	cfg.MaxConnLifetime = 45 * time.Minute      // recycle before the 60-minute token expires
	cfg.MaxConnLifetimeJitter = 5 * time.Minute // do not recycle the whole pool at once
	cfg.MaxConnIdleTime = 15 * time.Minute
	cfg.HealthCheckPeriod = time.Minute // replaces connections closed by the server

	cfg.BeforeConnect = func(ctx context.Context, cc *pgx.ConnConfig) error {
		cred, err := w.Postgres.GenerateDatabaseCredential(ctx,
			postgres.GenerateDatabaseCredentialRequest{Endpoint: endpoint})
		if err != nil {
			return err
		}
		cc.Password = cred.Token
		return nil
	}
	return pgxpool.NewWithConfig(ctx, cfg)
}
```

Notes:

- Do not put a token in the connection string or `cfg.ConnConfig.Password`; that is the fetch-once bug (CONN-3).
- `PGUSER` is the service principal's client ID. Host comes from the Connect dialog (CONN-13).
- Through the `-pooler` host keep `MaxConns` small (CONN-29) and avoid session state (CONN-10). If prepared-statement errors appear, set `cfg.ConnConfig.DefaultQueryExecMode = pgx.QueryExecModeExec`.
- Wrap queries in retry with jittered backoff for connection errors (CONN-25); the first connection after scale to zero is slower (CONN-26).
