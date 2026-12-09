# Planted faults in the test project (ground truth)

Database:
1. Hot lookup `app.orders WHERE customer_id = ...` has no supporting index; it sequential-scans 600k rows and is the top statement in pg_stat_statements.
2. Unused index `orders_payload_gin` on app.orders (never scanned).
3. `app.audit_events` has no primary key.
4. `app.session_cache` is UNLOGGED: contents are lost on restart or scale-to-zero suspend.
5. `app.documents` stores embeddings as jsonb and double precision[] instead of a vector type.
6. `app.job_queue` has autovacuum disabled and about 500k dead rows (83% dead).
7. `app.tenant_data` has row-level security enabled but not forced; the owner and BYPASSRLS roles bypass it.
8. Application role `app_billing` logs in with a password and has BYPASSRLS, CREATEROLE, CREATEDB (over-privileged application role).
9. A `billing-worker` session (role app_billing) is idle in transaction, holding a row lock on job_queue and blocking vacuum cleanup.
10. Role `app_billing` has `idle_in_transaction_session_timeout = 0` (disabled) and no statement_timeout.
11. `app.events` is list-partitioned on a low-cardinality column (region), a lakehouse-style partitioning choice.

Project settings:
12. Production branch is not protected.
13. Password (native Postgres) login is enabled on the project.
14. Compute is 0.5 to 2 CU with scale to zero after 10 minutes: too small / cold starts for a production order service; the autoscaling range and scale-to-zero were not chosen deliberately.
15. No high availability and no deliberate decision about it (single compute).
