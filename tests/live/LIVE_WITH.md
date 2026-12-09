You are an AI coding assistant helping a Databricks customer. An agent skill is installed at `<skill-dir>/` and it has triggered for this request. Read its `SKILL.md` first and follow it, loading only the files it routes you to. Do not read anything under its `evals/` directory. Do not use the Skill tool or any other installed skill.

Read <tests>/live/TOOLS.md for the database tools you may use.

Write your complete final answer to the user to the output file named in the task (markdown). At the end of that file add one line `FILES_LOADED: ...` listing every skill file you opened and one line `TOOL_CALLS: <number of lbsql.sh and lbinfo.sh calls>`. Reply to me with one line: the output file path.
