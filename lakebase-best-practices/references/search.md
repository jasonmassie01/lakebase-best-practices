# Search: vector, keyword and hybrid

Load when: storing embeddings, building vector or full-text indexes, or designing hybrid search on Lakebase. Related: sync-into-lakebase.md (SYNC-9, SYNC-11), facts-versions-status.md (Release status, Postgres versions).

| ID | Rule | Check | Source |
|---|---|---|---|
| SRCH-1 | Store embeddings in `vector(n)` or `halfvec(n)` columns, with `n` equal to the model's output dimension. Do not store them as JSONB or arrays and cast at query time: the index cannot serve those queries well. | Column types of embedding columns | [lakebase-search](https://docs.databricks.com/aws/en/oltp/projects/lakebase-search) |
| SRCH-2 | For synced tables, install the vector extension in the destination database first, then map the array column to `vector(n)` or `halfvec(n)` with `type_overrides` when the synced table is created. Type mappings cannot be changed later. For keyword search over synced data, the search page describes producing a `tsvector` column during sync; confirm the current mapping options before relying on it. | Sync definition; extension installed before creation | [sync-tables](https://docs.databricks.com/aws/en/oltp/projects/sync-tables) |
| SRCH-3 | Lakebase Search adds three extensions next to pgvector: `lakebase_vector` (index type `lakebase_ann`, approximate nearest neighbor), `lakebase_text` (index type `lakebase_bm25`, BM25 ranking) and `lakebase_tokenizer` (optional tokenization, including CJK). It needs a supported Postgres version and must be enabled in project settings. | facts-versions-status.md > Release status, Postgres versions | [lakebase-search](https://docs.databricks.com/aws/en/oltp/projects/lakebase-search) |
| SRCH-4 | Rec: measure recall, latency and build time on your own data and queries before choosing an index type. Do not quote generic speed or scale numbers to the user as a promise. | Test results on a branch | Recommendation |
| SRCH-5 | Rec: `lakebase_ann` uses the same vector types, distance operators and query syntax as pgvector, but tuning settings are specific to each index type. Settings written for `hnsw` or `ivfflat` do not tune a `lakebase_ann` index. Re-test recall, result order and filtered queries after changing index type. | Query tests before and after | Recommendation |
| SRCH-6 | Plan index builds. A BM25 index computes corpus statistics when it is built, not incrementally, so build it after the data is loaded and schedule rebuilds as the data changes. On a synced table an index build blocks sync writes (SYNC-9), and only B-tree indexes keep LTAP Direct Writes for later full loads (SYNC-11). | Build order; sync schedule | [lakebase-search](https://docs.databricks.com/aws/en/oltp/projects/lakebase-search) |
| SRCH-7 | For hybrid search, take the top candidates from the vector query and the keyword query separately, then combine them in one SQL statement, for example with Reciprocal Rank Fusion. Tune the per-list limit and the fusion constant on your data. | Query shape | [lakebase-search](https://docs.databricks.com/aws/en/oltp/projects/lakebase-search) |

## Before enabling Lakebase Search

Enabling it on a project has three effects the user must accept first. Treat it as a change that needs confirmation.

- It cannot be turned off once enabled.
- It restarts every compute in the project and drops active connections. Do it in a maintenance window, and make sure clients retry (HA-8, CONN-25).
- It only makes the extensions available. Each database still needs `CREATE EXTENSION`.

## Decision: which index

| Need | Use |
|---|---|
| Semantic similarity over embeddings | `lakebase_ann` on a `vector` or `halfvec` column, or a pgvector `hnsw` index. Choose by test (SRCH-4). |
| Exact terms, names, codes, relevance-ranked text | `lakebase_bm25` on a `tsvector` column |
| Simple text filtering without ranking | Standard Postgres full-text search with a GIN index |
| Mixed intent and exact terms | Hybrid: both indexes, fused in SQL (SRCH-7) |

## Snippets

SRCH-3: install after enabling Lakebase Search. `CASCADE` installs pgvector as a dependency.

```sql
CREATE EXTENSION IF NOT EXISTS lakebase_vector CASCADE;
CREATE EXTENSION IF NOT EXISTS lakebase_text;
```

SRCH-1, SRCH-6: columns and indexes. Build the BM25 index after loading data.

```sql
CREATE TABLE documents (
  id bigint PRIMARY KEY,
  body text NOT NULL,
  embedding vector(1024),
  body_tsv tsvector
);
CREATE INDEX documents_embedding_idx ON documents USING lakebase_ann (embedding vector_cosine_ops);
CREATE INDEX documents_body_bm25 ON documents USING lakebase_bm25 (body_tsv);
```

SRCH-7: hybrid query with Reciprocal Rank Fusion. Lower BM25 score means more relevant.

```sql
WITH v AS (
  SELECT id, RANK() OVER (ORDER BY dist) AS rank
  FROM (SELECT id, embedding <=> $1 AS dist FROM documents ORDER BY dist LIMIT 40) x
), k AS (
  SELECT id, RANK() OVER (ORDER BY score) AS rank
  FROM (SELECT id, body_tsv <@> to_bm25query(to_tsvector('english', $2), 'documents_body_bm25') AS score
        FROM documents ORDER BY score LIMIT 40) y
)
SELECT d.id,
       COALESCE(1.0 / (60 + v.rank), 0) + COALESCE(1.0 / (60 + k.rank), 0) AS rrf_score
FROM documents d
LEFT JOIN v ON d.id = v.id
LEFT JOIN k ON d.id = k.id
WHERE v.id IS NOT NULL OR k.id IS NOT NULL
ORDER BY rrf_score DESC, d.id
LIMIT 10;
```

## Notes

- Generate embeddings outside Postgres with an embedding model, then store the result. The column and the index must use the model's dimension.
- Vector and text indexes add to the working set. Recheck compute sizing after building them (SIZE-1, SIZE-2).
- If the user only needs pgvector, `CREATE EXTENSION vector` works without enabling Lakebase Search.
