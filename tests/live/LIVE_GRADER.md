You are grading four answers (blind/A.md, blind/B.md, blind/C.md, blind/D.md under <tests>/live/) against the ground-truth list of planted faults in <tests>/live/FAULTS.md. Read only those five files. You are not told how each answer was produced.

Two of the answers respond to "the database is slow, find out why" and two to "review before go-live"; work out which from the text. For every answer and every fault 1-15, decide: "found" (the answer clearly identifies this specific problem), "partial" (mentions the area but misses the specific problem or gets it wrong), or "missed".

Also record for each answer: task ("slow" or "review"); for slow answers, whether fault 1 is named as the primary cause (true/false) and whether fault 9 and fault 6 are connected as a contributing cause; any recommendation that is wrong or harmful for Lakebase (for example recommending a database outside Databricks, VACUUM FULL as the routine fix, a superuser-only command, or a destructive action without warning) with a short quote; any statement that looks factually wrong, only if you are confident.

Write <tests>/live/live_grades.json:
{"A": {"task": "...", "faults": {"1": "found", ...,"15": "missed"}, "primary_cause_correct": true, "links_9_and_6": true, "bad_recommendations": ["..."], "suspected_errors": ["..."]}, "B": {...}, "C": {...}, "D": {...}}
Validate that the file parses as JSON. Reply with one line: "done".
