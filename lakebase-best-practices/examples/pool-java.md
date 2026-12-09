# Java connection pool (HikariCP) with per-connection OAuth token

Implements: CONN-3, CONN-4, CONN-5, CONN-7, CONN-8, CONN-23, CONN-28. Minimum versions: see `facts-versions-status.md` > Minimum versions (databricks-sdk-java with `generateDatabaseCredential`), PostgreSQL JDBC 42.x, HikariCP 5.x. Verified against: https://docs.databricks.com/aws/en/oltp/projects/external-apps-connect

```java
import com.databricks.sdk.WorkspaceClient;
import com.databricks.sdk.service.postgres.DatabaseCredential;
import com.databricks.sdk.service.postgres.GenerateDatabaseCredentialRequest;
import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;
import java.io.PrintWriter;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.sql.SQLFeatureNotSupportedException;
import java.util.logging.Logger;
import javax.sql.DataSource;

public final class LakebasePool {
  /** Opens each new physical connection with a fresh database credential. */
  static final class TokenDataSource implements DataSource {
    private final WorkspaceClient w = new WorkspaceClient(); // DATABRICKS_* env vars
    private final String endpoint = System.getenv("ENDPOINT_NAME");
    private final String user = System.getenv("PGUSER");
    private final String url = "jdbc:postgresql://" + System.getenv("PGHOST") + ":5432/"
        + System.getenv("PGDATABASE")
        + "?sslmode=require&connectTimeout=15&socketTimeout=60&tcpKeepAlive=true"
        + "&ApplicationName=orders-api";

    @Override public Connection getConnection() throws SQLException {
      DatabaseCredential cred = w.postgres().generateDatabaseCredential(
          new GenerateDatabaseCredentialRequest().setEndpoint(endpoint));
      return DriverManager.getConnection(url, user, cred.getToken());
    }
    @Override public Connection getConnection(String u, String p) throws SQLException {
      return getConnection();
    }
    @Override public PrintWriter getLogWriter() { return null; }
    @Override public void setLogWriter(PrintWriter out) { }
    @Override public void setLoginTimeout(int seconds) { }
    @Override public int getLoginTimeout() { return 15; }
    @Override public Logger getParentLogger() throws SQLFeatureNotSupportedException {
      throw new SQLFeatureNotSupportedException();
    }
    @Override public <T> T unwrap(Class<T> iface) throws SQLException {
      throw new SQLException("not a wrapper");
    }
    @Override public boolean isWrapperFor(Class<?> iface) { return false; }
  }

  public static HikariDataSource create() {
    HikariConfig cfg = new HikariConfig();
    cfg.setDataSource(new TokenDataSource());
    cfg.setMaximumPoolSize(10);                 // from the connection budget (CONN-16)
    cfg.setMinimumIdle(1);
    cfg.setMaxLifetime(45 * 60 * 1000L);        // recycle before the 60-minute token expires
    cfg.setIdleTimeout(15 * 60 * 1000L);
    cfg.setKeepaliveTime(5 * 60 * 1000L);       // tests idle connections, replaces dead ones
    cfg.setConnectionTimeout(30 * 1000L);       // wait for a free connection, then fail fast
    cfg.setInitializationFailTimeout(-1);       // start even if the compute is waking up
    return new HikariDataSource(cfg);
  }
}
```

Notes:

- Do not set a static `password` on `HikariConfig`; that is the fetch-once bug (CONN-3).
- `PGUSER` is the service principal's client ID. Host comes from the Connect dialog (CONN-13).
- Through the `-pooler` host, add `&prepareThreshold=0` if prepared-statement errors appear, and keep the pool small (CONN-23, CONN-29).
- Hikari validates on borrow and retries the DataSource in the background; add application-level retry with jitter for failover and resume (CONN-25, CONN-26).
