# Node.js connection pool (pg) with OAuth token over REST

Implements: CONN-3, CONN-4, CONN-5, CONN-7, CONN-8, CONN-28. Minimum versions: Node 18 (global `fetch`), `pg` 8.x. No Databricks SDK is needed. Verified against: https://docs.databricks.com/aws/en/oltp/projects/external-apps-manual-api

```javascript
import pg from 'pg';

const { DATABRICKS_HOST, DATABRICKS_CLIENT_ID, DATABRICKS_CLIENT_SECRET, ENDPOINT_NAME } = process.env;

// Step 1: service principal secret -> workspace OAuth token.
async function getWorkspaceToken() {
  const basic = Buffer.from(`${DATABRICKS_CLIENT_ID}:${DATABRICKS_CLIENT_SECRET}`).toString('base64');
  const res = await fetch(`${DATABRICKS_HOST}/oidc/v1/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Authorization: `Basic ${basic}` },
    body: 'grant_type=client_credentials&scope=all-apis',
  });
  if (!res.ok) throw new Error(`workspace token failed: ${res.status}`);
  const data = await res.json();
  return { token: data.access_token, expires: Date.now() + data.expires_in * 1000 };
}

// Step 2: workspace token -> database credential (this is the Postgres password).
async function getDatabaseCredential(workspaceToken) {
  const res = await fetch(`${DATABRICKS_HOST}/api/2.0/postgres/credentials`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${workspaceToken}` },
    body: JSON.stringify({ endpoint: ENDPOINT_NAME }),
  });
  if (!res.ok) throw new Error(`database credential failed: ${res.status}`);
  const data = await res.json();
  return { token: data.token, expires: new Date(data.expire_time).getTime() };
}

// Cache each token and refresh 5 minutes before it expires.
function cached(fetchFn) {
  let cache = null;
  return async () => {
    if (!cache || Date.now() >= cache.expires - 5 * 60 * 1000) cache = await fetchFn();
    return cache.token;
  };
}
const workspaceToken = cached(getWorkspaceToken);
const databaseToken = cached(async () => getDatabaseCredential(await workspaceToken()));

export const pool = new pg.Pool({
  host: process.env.PGHOST,
  port: 5432,
  database: process.env.PGDATABASE,
  user: process.env.PGUSER,            // service principal client ID
  password: databaseToken,             // async function, called for every new connection
  ssl: { rejectUnauthorized: true },
  application_name: 'orders-api',
  max: 10,                             // from the connection budget (CONN-16)
  maxLifetimeSeconds: 45 * 60,         // recycle before the 60-minute token expires
  idleTimeoutMillis: 15 * 60 * 1000,
  connectionTimeoutMillis: 60 * 1000,  // allows for wake-up from scale to zero
  keepAlive: true,
});
pool.on('error', (err) => console.error('idle client error', err.message)); // do not crash

const { rows } = await pool.query('SELECT current_user, current_database()');
console.log(rows[0]);
```

Notes:

- The workspace token from step 1 is not a database password (CONN-5). The service principal needs "Workspace access" (CONN-6).
- In serverless functions use the `-pooler` host, `max: 1` to `2` per instance, and no session state (CONN-9, CONN-10, CONN-29).
- Wrap queries in retry with jittered backoff for connection errors (CONN-25).
