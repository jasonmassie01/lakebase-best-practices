# Production decisions

Load when: designing a production system or reviewing one before go-live. This file alone is enough to write the decision record and to flag undecided settings. Open at most two more files, for the decisions that need detail (usually connections and sizing).

Each row must be decided on purpose, with a one-line reason. Defaults are often wrong for production and nobody notices until an incident.

| ID | Rule | Check | Source |
|---|---|---|---|
| DEC-1 | In a design, output this table with a choice and a reason per row. In a review, read the current settings and ask for the reason where none is evident. A production setting below with no stated reason is an Operational finding. | The decision record exists and is complete | Recommendation |

| Decision | Options | What decides it | Rules | File |
|---|---|---|---|---|
| High availability | Off, or 1 to 3 secondaries | Uptime target above 99.9%; tolerance for an outage while a compute is replaced; cost of extra always-on computes. Not every application needs it. | HA-10, HA-1 to HA-9 | `availability-and-recovery.md` |
| Readable secondaries | Off, or on with two or more | Whether reads must continue through a failover | HA-4, HA-5 | `availability-and-recovery.md` |
| Production branch protection | Protected or not | Almost always protected: blocks delete and reset, exempt from inactivity archival, data prioritized in the storage cache. One per project. | BR-8 | `branching-and-cicd.md` |
| Password login | Off, or on for named tools | Whether any client cannot rotate a token hourly. Off by default on new projects; older projects keep their setting. Project and per-endpoint settings. | CONN-31, CONN-32 | `connections-auth.md` |
| Autoscaling range | Minimum and maximum CU | Working set, connection budget, peak load; maximum minus minimum at most 16 CU. Do not keep the range the project was created with. | SIZE-12, SIZE-1 to SIZE-5 | `placement-and-sizing.md` |
| Scale to zero | On with a timeout, or off | Latency target after idle. Only with a maximum of 32 CU or less, never with HA. On by default for production with a 24-hour timeout. | SIZE-7, SIZE-8 | `placement-and-sizing.md` |
| Pooled or direct connections | Per client | Client count and lifetime; session features in use; total against the connection limit (CONN-16) | CONN-19, CONN-16 | `connections-pooling.md` |
| Restore window | 2 to 30 days (default 7) | Recovery requirement against storage cost | REC-1, COST-5 | `availability-and-recovery.md` |
| Snapshots | None, or a schedule | Retention beyond the restore window | REC-2 | `availability-and-recovery.md` |
| Cost attribution | Tags and budget policy | Who pays | SEC-13 | `security.md` |

Sources: [high-availability](https://docs.databricks.com/aws/en/oltp/projects/high-availability), [protected-branches](https://docs.databricks.com/aws/en/oltp/projects/protected-branches), [manage-roles](https://docs.databricks.com/aws/en/oltp/projects/manage-roles), [manage-computes](https://docs.databricks.com/aws/en/oltp/projects/manage-computes), [scale-to-zero](https://docs.databricks.com/aws/en/oltp/projects/scale-to-zero), [point-in-time-restore](https://docs.databricks.com/aws/en/oltp/projects/point-in-time-restore).
