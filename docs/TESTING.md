# lakebase-best-practices: test results

Skill version 0.2.0, built and tested 2026-12-09. Facts verified against public docs 2026-12-08.

## Status

| Layer | Status | Result |
|---|---|---|
| Lint (size limits, rule IDs, router targets) | Done | 0 problems, 205 rule IDs |
| Source links (56 URLs in references) | Done | 0 broken |
| Behavior tests, 20 prompts, with skill (v0.2) | Done | 20 of 20 pass |
| Behavior tests, same prompts, without skill | Done | 3 of 20 pass |
| Trigger selection, 32 prompts | Done | 32 of 32 correct |
| Context load per request (estimate) | Done | median about 3,700 tokens, max about 6,300 |
| health_check.sql on real Lakebase | Done | Runs clean on Postgres 16, 17, 18 and 19 (4 projects in an AWS us-west-2 test workspace): 20 sections, 0 errors |
| Seeded-fault tests, 15 planted faults (live test 16) | Done | "Slow" diagnosis: 8 then 9 found with skill, 3 without. Go-live review: 13 and 13 with skill, 10 without |
| Azure | NOT TESTED live | accepted blind spot; rules cite Azure docs |

## Behavior tests

| Version | With skill | Without skill | Median tokens loaded | Max | Over 4,000 |
|---|---|---|---|---|---|
| 0.1.0 | 19 of 20 | 3 of 20 | about 5,850 | about 12,800 | 17 of 20 |
| 0.2.0 | 20 of 20 | (same baseline) | about 3,700 | about 6,300 | 7 of 20 |

Release gates from the spec: at least 18 of 21 pass (20 of 20 prompt tests; test 16 ran live as the seeded-fault "slow" scenario and is reported separately); every connection test passes (4, 5, 10, 17, 18, 19, 20: all pass); median under 4,000 tokens (met); no test over 8,000 (met).

What changed between 0.1.0 and 0.2.0, all prompted by test results:
- facts.md (2,250 tokens, opened on 15 of 20 requests) split into three files; rules told to carry their own numbers.
- SKILL.md cut from about 1,580 to about 1,320 tokens; the decision record moved to references/decisions.md.
- Question limit reworded after test 15 asked five questions.
- PLACE-2 now names the sync mechanisms and their status (test 1 regressed after the context cut).
- CONN-16 corrected: the budget is checked against the limit of the effective size (smaller of maximum CU and 8 x minimum CU), not "the minimum size".
- Description gained "OLTP, agent state, online feature stores" after one trigger miss.

## Live seeded-fault tests

Scratch project `lbp-skill-test` in an AWS test workspace (Postgres 19, 0.5 to 2 CU), created for this test and deleted afterwards. 15 faults were planted: 11 in the database (missing index on a hot lookup, unused index, table without a primary key, unlogged table, embeddings stored as jsonb, a table with autovacuum off and 83% dead rows, row-level security not forced, an over-privileged password role, a stuck idle-in-transaction session, role timeouts disabled, low-cardinality partitioning) and 4 in project settings (unprotected production branch, password login on, undersized compute with scale to zero, no HA decision). Agents had read-only SQL and read-only settings access. The list is in live/FAULTS.md.

| Scenario | Run | Found | Partial | Missed | Named the missing index as main cause |
|---|---|---|---|---|---|
| "The database is slow" | Without skill | 3 | 2 | 10 | Yes |
| "The database is slow" | With skill, first run | 8 | 3 | 4 | Yes |
| "The database is slow" | With skill, after fixes | 9 | 1 | 5 | No: ranked it third, behind the stuck session and dead rows |
| Go-live review | Without skill | 10 | 2 | 3 | n/a |
| Go-live review | With skill, first run | 13 | 1 | 1 | n/a |
| Go-live review | With skill, after fixes | 13 | 1 | 1 | n/a (this run missed the missing index) |

What this shows:
- The skill helps most on breadth: it finds settings and schema problems a plain diagnosis does not look for. On the go-live review the baseline was already good (10 of 15).
- It did not improve root-cause ranking. In the rerun the skill-assisted answer put the missing index third.
- Both with-skill reruns came after fixes prompted by the first run, and results moved sideways, not clearly up. One run per cell: differences of one or two faults are noise.

Fixes made from the live runs:
- health_check.sql gained four checks: autovacuum switched off per table (both arms missed this fault), large tables read mostly by sequential scan, top statements from pg_stat_statements, and table settings in the dead-rows check. The last two were added after the final agent run and are verified only by running the script, not by another agent test.
- SKILL.md now says to run the health check and not open it (the first run read the script into context), and to run it during a go-live review.
- SCH-7 now says to end the blocking session before a manual VACUUM.

Grader notes worth a look (not verified): one with-skill answer called a role timeout change "safe to apply" without warning it terminates idle transactions; one recommended tuning autovacuum on a table where it was disabled.

## How the tests were run, and their limits

- Each prompt ran in a fresh agent told to read SKILL.md and follow it (simulated skill loading), or told to answer with no skill. Answers were graded by separate agents against the criteria in evals/prompts.yaml.
- The criteria were written from the skill's own rules, so they favor the skill. The 3 of 20 baseline is a measure of "does not already know these specifics", not of general quality.
- 0.1.0 grading was blind to arm in file naming only; skill answers cite rule IDs, so graders could tell. 0.2.0 was graded single-arm.
- Tests 1, 15 and 21 were re-run after fixes those same tests prompted, so 20 of 20 is partly tuned to this test set. A fresh prompt set would be a fairer check.
- Token counts are estimates: characters of the files each agent reported opening, divided by 4.
- Test agents could see the test author's local notes index, which includes some Lakebase notes. This applies to both arms.
- Never executed: the Java pool example (no JDK), the Terraform example beyond `terraform fmt`, the CI shell outline, the Python, Go and Node pool examples against a real endpoint (syntax-checked only).
- The scratch project's display name contained "seeded-fault tests", visible to both arms through the settings tool.

## Files

- `tests/prompt-tests/`: prompts and criteria (inputs); answers with the skill (v0.1 and v0.2) and without it; per-criterion grades; files loaded per test (`tokens-*.json`); the briefs given to test and grader agents.
- `tests/trigger-tests/`: the selection task, choices and results for both description versions.
- `tests/live/`: the planted-fault list (`FAULTS.md`), `seed.sql`, the read-only tools the agents used, the four answers plus two reruns, and grades.
- Raw health-check output from the test databases is not included.
