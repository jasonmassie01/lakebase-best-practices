# Availability and recovery

Load when: uptime targets, high availability, failover behavior, read replicas, restore, snapshots or disaster recovery. Related: `connections-pooling.md` (reconnect rules, `-ro` routing).

| ID | Rule | Check | Source |
|---|---|---|---|
| HA-1 | HA is one primary plus one to three secondaries in other availability zones. `group` min and max are the TOTAL compute count and must be equal (1 primary + 2 secondaries = 3). | Endpoint `group` | [high-availability][ha] |
| HA-2 | HA requires scale to zero off. All computes share one autoscaling range, and secondaries are never smaller than the primary. | Endpoint settings | [high-availability][ha] |
| HA-3 | HA is set per endpoint. It can be set at project creation for the first endpoint. New branches and later endpoints do not inherit it. | Each production endpoint | [high-availability][ha] |
| HA-4 | Secondaries serve reads only when read access is enabled, through the `-ro` hostname. Otherwise they are standby only. | Read access setting | [high-availability][ha] |
| HA-5 | With readable secondaries, use two or more. With one, `-ro` reads stop during failover until a replacement is ready. | Secondary count | [high-availability][ha] |
| HA-6 | Rec: size so one remaining secondary can carry the full read load; `-ro` runs at reduced capacity during failover. | Read load versus one compute | Recommendation |
| HA-7 | Reads on secondaries and replicas are eventually consistent. Keep read-your-writes paths on the primary. | Code paths using `-ro` or replicas | [read-replicas][rr] |
| HA-8 | Failover terminates existing connections; the primary hostname does not change. Every client needs retry with backoff, TCP keepalives and a connect timeout. | Client configuration | [high-availability][ha] |
| HA-9 | The SLA is 99.99% for HA endpoints and 99.9% for single compute. Connection strings to secondaries are excluded. | Stated uptime target | [lakebase-sla][sla] |
| HA-10 | Decide HA on purpose for each production endpoint and record the reason either way. Not every application needs it: it adds one to three always-on computes and removes scale to zero. | Decision record | [high-availability][ha] |
| REPL-1 | Read replicas are separate endpoints for read scaling (limit in `facts-limits-regions.md` > Project limits). They can autoscale and scale to zero. They are not promoted on failover. | Purpose of each replica | [read-replicas][rr] |
| REPL-2 | Replicas count toward the limit of concurrently active computes per project. | Compute count | [manage-projects][mp] |
| REPL-3 | After resizing the primary, restart its replicas so their settings match. | Change procedure | [manage-read-replicas][mrr] |
| REPL-4 | Rec: a new or resumed replica starts with a cold cache. Warm it with representative queries before routing traffic. | Rollout plan | Recommendation |
| REC-1 | Point-in-time restore covers a configurable window (range and default in `facts-compute-connections.md` > Timeouts). A restore creates a new branch; applications must be pointed at it. | Restore window | [point-in-time-restore][pitr] |
| REC-2 | Use snapshots for retention beyond the restore window. Root branches only; manual snapshots are capped per project, scheduled ones are not. Snapshot storage is billed. | Retention requirement | [snapshots][sn] |
| REC-3 | A deleted project is recoverable for 7 days, and its ID stays reserved for that time. | Deletion procedure | [manage-projects][mp] |
| REC-4 | Cross-region disaster recovery is not generally available (access by application) and failover is manual. Do not design on it without confirmed access. | DR requirement | [disaster-recovery][dr] |
| REC-5 | Planned updates restart each compute for a few seconds, in the project's update window. Pick the window, and rely on HA-8 to ride through. | Update window | [updates][up] |
| REC-6 | Rec: before go-live, test a restore to a new branch and confirm clients reconnect after a compute restart. | Runbook | Recommendation |

## Decision: does this endpoint need HA?

| Signal | Leans to |
|---|---|
| Uptime target above 99.9%, or an outage while a compute is replaced is not acceptable | HA on |
| Reads must continue through a failover | HA on, read access on, two or more secondaries (HA-5) |
| Dev, test, CI, internal tools that tolerate a short outage | HA off |
| Needs scale to zero | HA off (HA-2) |
| Cost: each secondary is a full always-on compute | Count them in the estimate (COST-1) |

Record the choice and reason in the decision record either way (HA-10).

## HA secondaries versus read replicas

| | HA secondary | Read replica |
|---|---|---|
| Purpose | Failover, optionally reads | Read scaling |
| Promoted on failover | Yes | No |
| Hostname | Shared `-ro` (if read access on) | Its own endpoint |
| Scale to zero | No | Yes |
| Size | At least the primary's | Set independently |
| Consistency | Eventually consistent | Eventually consistent |

## Failover checklist for clients

- Retry with backoff and jitter on connection errors (see CONN-25).
- TCP keepalives and a connect timeout, so a dead primary is detected instead of hanging.
- Separate pool for `-ro` reads; expect its connections on the promoted secondary to drop.
- No customer-triggered failover test is documented; test reconnect behavior with a compute restart (REC-6).

[ha]: https://docs.databricks.com/aws/en/oltp/projects/high-availability
[rr]: https://docs.databricks.com/aws/en/oltp/projects/read-replicas
[mrr]: https://docs.databricks.com/aws/en/oltp/projects/manage-read-replicas
[sla]: https://www.databricks.com/legal/sla/lakebase-sla
[mp]: https://docs.databricks.com/aws/en/oltp/projects/manage-projects
[pitr]: https://docs.databricks.com/aws/en/oltp/projects/point-in-time-restore
[sn]: https://docs.databricks.com/aws/en/oltp/projects/snapshots
[dr]: https://docs.databricks.com/aws/en/oltp/projects/disaster-recovery
[up]: https://docs.databricks.com/aws/en/oltp/projects/updates
