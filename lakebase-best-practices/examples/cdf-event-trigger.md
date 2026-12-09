# Event trigger: REPLICA IDENTITY FULL on new tables

Implements: CDF-3. Minimum versions: any Postgres version that supports Change Data Feed (facts-versions-status.md > Postgres versions). Verified against: https://docs.databricks.com/aws/en/oltp/projects/lakebase-cdf

Run on a direct connection, in each database that has a feed, as a role allowed to create event triggers (for example the project owner).

```sql
-- 1. Function: after each CREATE TABLE, set the identity on the new table.
CREATE OR REPLACE FUNCTION public.set_full_replica_identity()
RETURNS event_trigger
LANGUAGE plpgsql
AS $$
DECLARE
  obj record;
BEGIN
  FOR obj IN
    SELECT * FROM pg_event_trigger_ddl_commands()
    WHERE command_tag = 'CREATE TABLE'
      -- Optional: limit to the schemas that have a feed.
      -- AND schema_name IN ('public', 'app')
  LOOP
    EXECUTE format('ALTER TABLE %s REPLICA IDENTITY FULL;', obj.object_identity);
  END LOOP;
END $$;

-- 2. Trigger: fire at the end of every CREATE TABLE.
CREATE EVENT TRIGGER set_full_replica_identity_on_create
  ON ddl_command_end
  WHEN TAG IN ('CREATE TABLE')
  EXECUTE FUNCTION public.set_full_replica_identity();

-- 3. Existing tables: the trigger only covers tables created from now on.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT table_schema, table_name FROM information_schema.tables
           WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
  LOOP
    EXECUTE format('ALTER TABLE %I.%I REPLICA IDENTITY FULL;', r.table_schema, r.table_name);
  END LOOP;
END $$;

-- 4. Verify: this must return no rows for a feed schema.
SELECT n.nspname, c.relname
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND n.nspname = 'public' AND c.relreplident <> 'f';
```

Notes:

- The function and trigger are from the public page. The commented schema filter is an addition: without it the trigger applies to every schema in the database.
- `REPLICA IDENTITY FULL` writes the whole old row to the write-ahead log on updates and deletes. Expect more log volume on wide, frequently updated tables.
- Partitioned tables are not supported by Change Data Feed, so keep them out of feed schemas (SCH-2).
- Event triggers are per database. Repeat in each database that has a feed.
- A new table appears in the feed only after it has at least one row.
