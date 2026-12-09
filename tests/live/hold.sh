#!/bin/bash
# Holds an idle-in-transaction session as the password role (planted fault F9).
cd "$(dirname "$0")"
HOST=$(databricks postgres get-endpoint projects/lbp-skill-test/branches/production/endpoints/primary -p "$DBX_PROFILE" -o json | python3 -I -c "import sys,json; print(json.load(sys.stdin)['status']['hosts']['host'])")
export PGPASSWORD="$(cat .apppw)" PGUSER=app_billing PGHOST="$HOST" PGDATABASE=databricks_postgres PGSSLMODE=require PGAPPNAME=billing-worker
( echo "BEGIN;"; echo "UPDATE app.job_queue SET attempts = attempts + 1 WHERE id = 1;"; sleep 2400 ) | psql -X -q
