# CI/CD: one expiring branch per pull request

Implements: CI-1, CI-2, CI-3, BR-2, CONN-5, CONN-12. Recommended pattern, not a documented Databricks workflow. Minimum versions: Databricks CLI with `create-branch --ttl` (see facts-versions-status.md > Minimum versions). Verified against: https://docs.databricks.com/aws/en/oltp/projects/cli and `databricks postgres <command> --help`.

```bash
#!/usr/bin/env bash
set -euo pipefail
PROJECT="projects/my-app"                      # your project
BRANCH_ID="ci-pr-${PR_NUMBER}"                 # CI-5
BRANCH="${PROJECT}/branches/${BRANCH_ID}"

# 1. Create the branch from production with a short expiry (CI-1, BR-2).
databricks postgres create-branch "$PROJECT" "$BRANCH_ID" --ttl 4h \
  --json "{\"spec\": {\"source_branch\": \"${PROJECT}/branches/production\"}}"

# 2. Make sure it has a read-write endpoint (CI-2). Small, scales to zero.
if [ "$(databricks postgres list-endpoints "$BRANCH" -o json | jq 'length')" = "0" ]; then
  databricks postgres create-endpoint "$BRANCH" primary --json '{"spec": {
    "endpoint_type": "ENDPOINT_TYPE_READ_WRITE",
    "autoscaling_limit_min_cu": 0.5, "autoscaling_limit_max_cu": 2,
    "suspend_timeout_duration": "300s"}}'
fi
ENDPOINT=$(databricks postgres list-endpoints "$BRANCH" -o json | jq -r '.[0].name')
HOST=$(databricks postgres get-endpoint "$ENDPOINT" -o json | jq -r '.status.hosts.host')

# 3. Short-lived database credential for the CI identity (CONN-5). Keep it out of logs.
export PGPASSWORD=$(databricks postgres generate-database-credential "$ENDPOINT" -o json | jq -r '.token')
export PGHOST="$HOST" PGPORT=5432 PGDATABASE="app" PGUSER="$CI_SERVICE_PRINCIPAL_ID" PGSSLMODE=require

# 4. Run migrations and tests on the DIRECT host, not the pooler (CONN-12).
./run-migrations.sh        # your tool: versioned, idempotent (CI-3)
./run-tests.sh

# 5. Tear down when the pull request closes. The expiry is the fallback.
databricks postgres delete-branch "$BRANCH"
```

Notes:

- The CI identity needs a Postgres role on the branch. Roles are copied from production at branch time, so create the role on production once.
- Confirm the JSON shape of `list-endpoints` and `generate-database-credential` output with your CLI version; adjust the `jq` paths if they differ.
- If production is a protected branch, password roles on the new branch get new passwords (BR-9). OAuth, as used here, is unaffected.
- Many open pull requests can reach the limit on concurrently active computes (facts-limits-regions.md > Project limits). Scale to zero keeps idle ones from counting.
- Promotion is not a merge: after the pull request merges, run the same migration on production (BR-4).
