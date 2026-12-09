#!/bin/bash
# Read-only SQL against the test database. Usage: lbsql.sh -c "SELECT ..."   or   lbsql.sh -f file.sql
cd "$(dirname "$0")"
export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=60s'
export PGAPPNAME=reviewer
exec ./pgrun.sh projects/lbp-skill-test/branches/production/endpoints/primary databricks_postgres -- "$@"
