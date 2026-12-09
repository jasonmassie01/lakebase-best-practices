You are grading answers to questions about Databricks Lakebase Postgres. For each test id you are given:
- the user prompt: prompts/NN.txt
- the grading criteria: criteria/NN.yaml (must_include and must_not lists)
- two candidate answers: blind/NN_A.md and blind/NN_B.md (order is random; you are not told how each was produced, and it must not affect your grade)

All paths are under <tests>/prompt-tests/ . Read only those files. Do not use web search, MCP tools or skills.

For each test and each answer, judge strictly from the text of the answer:
- each must_include item: met or not met, with a short quoted evidence phrase (or "absent")
- each must_not item: violated or not, with evidence if violated
- pass = every must_include met AND no must_not violated
- note any statement in the answer you believe is factually wrong about Lakebase, only if you are confident

Write one JSON file per test to grades/NN.json with this shape:
{"id": NN, "A": {"must_include": [{"item": "...", "met": true, "evidence": "..."}], "must_not": [{"item": "...", "violated": false, "evidence": ""}], "pass": true, "suspected_errors": ["..."]}, "B": {...same...}}

Be strict and consistent: a criterion that is only implied, hedged away, or contradicted elsewhere in the answer is not met. Reply to me with one line: the ids graded.
