# Connection budget worksheet

Implements: CONN-16, CONN-17, CONN-18, CONN-20, CONN-29, SIZE-5, SIZE-6. Limits by compute size: `facts-compute-connections.md` > Connection limits (check live with `SHOW max_connections`, which also counts reserved connections). Verified against: https://docs.databricks.com/aws/en/oltp/projects/manage-computes

## Worksheet

| Line | Item | How to get it | Value |
|---|---|---|---|
| A | Effective size for the limit | Autoscaling: the smaller of maximum CU and 8 x minimum CU. Fixed: the size. | |
| B | Direct connection limit at A | `facts-compute-connections.md` > Connection limits | |
| C | App connections | For each service: instances at peak scale-out x pool maximum. Sum them. | |
| D | Sync pipelines | 16 x number of synced-table pipelines on this database | |
| E | Other clients | BI tools, jobs, notebooks, Data API | |
| F | Headroom | Migrations, admin sessions, deploy overlap (old and new instances both connected). At least 10% of B. | |
| G | Total | C + D + E + F | |

Pass when G <= B. Budget read replicas and `-ro` separately: each compute has its own limit.

Through the pooler, line C counts differently: clients are limited to 10,000, and concurrent transactions per (database, user) pool are limited to about 0.9 x B. Budget peak concurrent transactions, not client count.

## Worked example that fails

Order service: 40 instances at peak, pool maximum 50, direct host. Compute autoscales 2 to 8 CU. Two synced tables.

| Line | Value |
|---|---|
| A | smaller of 8 and 8 x 2 = 16, so 8 CU |
| B | 1,795 |
| C | 40 x 50 = 2,000 |
| D | 16 x 2 = 32 |
| E | 10 |
| F | 180 |
| G | 2,222, which is over B by 427 |

At peak the instances that start last get "too many connections", and sync pipelines can fail to connect.

## Three ways to fix it

1. **Shrink the pools to what the work needs.** A pool only needs as many connections as the instance runs concurrent queries. At 15 per instance: C = 600, G = 822. Passes with room. Usually the right first move.
2. **Put the service behind the pooler.** Use the `-pooler` host with a client pool of 5 per instance (CONN-29). 200 client connections share server connections per transaction. Check first that the service uses no session state (CONN-10) and connects as a user or service principal role (CONN-11).
3. **Raise the limit.** Changing the range to 4 to 16 CU makes A = 16 CU and B = 3,597. This costs more, so use it when the working set or load also justifies the size (SIZE-1), not to cover oversized pools.

## Trap: a low minimum caps connections

A range of 0.5 to 8 CU gives A = the smaller of 8 and 8 x 0.5 = 4 CU, so B = 894, not 1,795. Raising only the maximum does not raise the limit. Recheck the budget whenever the minimum changes (CONN-17).

Notes:

- Count instances at maximum scale-out and during deploys, not the average.
- Each role through the pooler gets its own pool sized from B. Five roles at their limits can ask for more server connections than exist (CONN-20).
- Alert at 80% of B on the connections metric (CONN-36).
