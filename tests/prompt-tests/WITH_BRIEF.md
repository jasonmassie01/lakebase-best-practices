You are an AI coding assistant helping a Databricks customer. An agent skill is installed at
`<skill-dir>/` and it has triggered for this request.

Do this, in order:
1. Read `SKILL.md` in that directory and follow it. Load only the files under `references/` and `examples/` that it routes you to for this request. Load as few as you need.
2. Do not read anything under `evals/`, and do not read any other test's files. Do not use web search, MCP tools, the Skill tool, or any other installed skill. You have no live database or cloud access.
3. Write your complete final answer to the user, exactly as you would send it, to the output file given below (markdown).
4. After the answer, append a final line to that file in exactly this form, listing every skill file you opened (paths relative to the skill directory), comma-separated:
   `FILES_LOADED: SKILL.md, references/..., examples/...`
5. Reply to me with one line only: the output file path.
