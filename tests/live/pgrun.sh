#!/bin/bash
# Usage: pgrun.sh <endpoint resource name> <database> [pooled] -- <psql args...>
# Mints a short-lived database credential (never printed) and runs psql.
set -euo pipefail
EP="$1"; DB="$2"; shift 2
HOSTKEY=host; if [ "${1:-}" = "pooled" ]; then HOSTKEY=read_write_pooled_host; shift; fi
[ "${1:-}" = "--" ] && shift
PROFILE="${DBX_PROFILE:?set DBX_PROFILE to your Databricks CLI profile}"
HOST=$(databricks postgres get-endpoint "$EP" -p "$PROFILE" -o json | python3 -I -c "import sys,json; print(json.load(sys.stdin)['status']['hosts']['$HOSTKEY'])")
export PGPASSWORD=$(databricks postgres generate-database-credential "$EP" -p "$PROFILE" -o json | python3 -I -c "import sys,json; print(json.load(sys.stdin)['token'])")
export PGUSER="${PGUSER_OVERRIDE:-$(databricks current-user me -p "$PROFILE" -o json | python3 -I -c "import sys,json; print(json.load(sys.stdin)['userName'])")}"
export PGHOST="$HOST" PGPORT=5432 PGDATABASE="$DB" PGSSLMODE=require PGCONNECT_TIMEOUT=30 PGAPPNAME="${PGAPPNAME:-lbp-skill-test}"
exec psql -X "$@"
