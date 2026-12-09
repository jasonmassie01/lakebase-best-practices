You are the skill-selection step of an AI coding assistant. Two skills are installed. You see only their names and descriptions:

1. lakebase-best-practices: Design, size, review and troubleshoot Databricks Lakebase Postgres. Use for OLTP, agent state, online feature stores on Databricks, Lakebase vs Delta Lake placement, compute sizing, high availability, schema or query review, connection pooling and OAuth, sync with Unity Catalog, Terraform or bundle review, Postgres migration, and diagnosing slow queries, connection errors, sync failures or cost. For command syntax use databricks-lakebase.
2. databricks-lakebase: Databricks Lakebase Postgres: projects, scaling, connectivity, Lakebase synced tables, and Data API. Use when asked about Lakebase databases, OLTP storage, or connecting apps to Postgres on Databricks.

For each user message below, decide which skill(s) you would load before answering: "best-practices", "databricks-lakebase", "both", or "none". Judge only from the descriptions. Do not read any files except this one, and do not use other tools except to write the output file.

Write a JSON list to <tests>/trigger-tests/choices_v2.json of objects {"n": <number>, "choice": "..."} and reply with one line: "done".

Messages:
1. How do I generate a database credential from the command line?
2. Do we need high availability on our Lakebase production endpoint?
3. Write a PySpark job that deduplicates a Delta table.
4. How do we migrate our RDS Postgres database into Lakebase?
5. What is the exact syntax to resize a Lakebase endpoint with update-endpoint?
6. Is this databricks_postgres_branch Terraform set up correctly for production?
7. Can we run OLTP on Databricks for our order service? What are the trade-offs?
8. What is the difference between a B-tree and a GIN index?
9. Should this table live in Lakebase or in a Delta table?
10. Explain how MVCC works in PostgreSQL.
11. We keep hitting 'too many connections' on Lakebase.
12. My Postgres query on RDS is slow. How do I read this EXPLAIN plan?
13. Help me write a Snowflake stored procedure.
14. Configure PgBouncer on my own Kubernetes cluster.
15. How do I create a Unity Catalog volume?
16. Set up row-level security for a multi-tenant app on Lakebase.
17. Build a Mosaic AI Vector Search index over my documents.
18. Give me the Python SDK call to list Lakebase projects.
19. We want an online feature store on Databricks with single-digit millisecond lookups. How should we design it?
20. How do I tune autovacuum on Aurora PostgreSQL?
21. What is the CLI command to create a Lakebase branch?
22. Why is my Databricks SQL warehouse query spilling to disk?
23. Our Lakebase bill jumped last month. What should we check?
24. Our synced table from Unity Catalog into Postgres keeps failing. Why?
25. Optimize this Delta table with liquid clustering.
26. Review the connection pool in our app. It talks to Databricks Postgres.
27. How many CUs do I need for my Lakebase database?
28. How do I get the hostname of my Lakebase endpoint with the CLI?
29. Where should our LangGraph agent keep its checkpoints on Databricks, and how do we stop the table bloating?
30. Review this bundle. It has postgres_projects and postgres_endpoints resources.
31. Show me the command to delete a Lakebase project.
32. Set up Cloud SQL for PostgreSQL with a read replica.