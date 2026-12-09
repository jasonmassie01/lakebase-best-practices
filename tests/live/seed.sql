\set ON_ERROR_STOP off
CREATE SCHEMA IF NOT EXISTS app;
CREATE TABLE app.customers (id bigint PRIMARY KEY, name text, region text);
INSERT INTO app.customers SELECT g, 'customer '||g, (ARRAY['us','eu','apac'])[1+g%3] FROM generate_series(1,20000) g;
-- F1: hot lookup by customer_id has no index
CREATE TABLE app.orders (id bigint PRIMARY KEY, customer_id bigint, status text, total numeric(12,2), created_at timestamptz, payload jsonb);
INSERT INTO app.orders SELECT g, 1+(g*7919)%20000, (ARRAY['new','paid','shipped','done'])[1+g%4], (g%5000)/10.0, now()-(g%400)*interval '1 day',
  jsonb_build_object('note', repeat('x',120), 'channel', (ARRAY['web','app'])[1+g%2]) FROM generate_series(1,600000) g;
-- F2: indexes that nothing uses
CREATE INDEX orders_status_total_idx ON app.orders (status, total);
CREATE INDEX orders_payload_gin ON app.orders USING gin (payload);
-- F3: no primary key
CREATE TABLE app.audit_events (event_time timestamptz, actor text, action text, detail jsonb);
INSERT INTO app.audit_events SELECT now()-g*interval '1 minute','user'||g%50,'update','{}' FROM generate_series(1,50000) g;
-- F4: unlogged table holding state the app expects to keep
CREATE UNLOGGED TABLE app.session_cache (session_id text PRIMARY KEY, user_id bigint, data jsonb, updated_at timestamptz);
INSERT INTO app.session_cache SELECT md5(g::text), g, '{"cart":[1,2,3]}', now() FROM generate_series(1,5000) g;
-- F5: embeddings stored as jsonb and as float8[]
CREATE TABLE app.documents (id bigint PRIMARY KEY, body text, embedding jsonb, embedding_v2 double precision[]);
INSERT INTO app.documents SELECT g, 'doc '||g, to_jsonb(ARRAY(SELECT random() FROM generate_series(1,64))), ARRAY(SELECT random() FROM generate_series(1,64)) FROM generate_series(1,2000) g;
-- F6: churn table with autovacuum off, full of dead rows
CREATE TABLE app.job_queue (id bigint PRIMARY KEY, state text, attempts int, updated_at timestamptz) WITH (autovacuum_enabled = false);
INSERT INTO app.job_queue SELECT g,'queued',0,now() FROM generate_series(1,200000) g;
UPDATE app.job_queue SET state='running', attempts=1, updated_at=now();
UPDATE app.job_queue SET state='done', attempts=2, updated_at=now();
DELETE FROM app.job_queue WHERE id % 2 = 0;
-- F7: row-level security enabled but not forced, table owned by the connecting role
CREATE TABLE app.tenant_data (id bigint PRIMARY KEY, tenant_id int, secret text);
INSERT INTO app.tenant_data SELECT g, g%10, 'secret '||g FROM generate_series(1,1000) g;
ALTER TABLE app.tenant_data ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON app.tenant_data USING (tenant_id = current_setting('app.tenant_id', true)::int);
-- F10: Delta-style low-cardinality list partitioning
CREATE TABLE app.events (id bigint, region text, kind text, at timestamptz) PARTITION BY LIST (region);
CREATE TABLE app.events_us PARTITION OF app.events FOR VALUES IN ('us');
CREATE TABLE app.events_eu PARTITION OF app.events FOR VALUES IN ('eu');
CREATE TABLE app.events_apac PARTITION OF app.events FOR VALUES IN ('apac');
INSERT INTO app.events SELECT g,(ARRAY['us','eu','apac'])[1+g%3],'click',now() FROM generate_series(1,30000) g;
-- F8: application role with a password, broad privileges and no timeouts
CREATE ROLE app_billing LOGIN PASSWORD :'apppw';
GRANT databricks_superuser TO app_billing;
GRANT USAGE ON SCHEMA app TO app_billing;
GRANT ALL ON ALL TABLES IN SCHEMA app TO app_billing;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
ANALYZE;
SELECT 'seeded' AS status, (SELECT count(*) FROM app.orders) AS orders;
