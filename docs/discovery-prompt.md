# Discovery prompt (read-only)

Paste this into your main bot before importing anything. It writes nothing; it returns a report you can paste back into your own LLM session to plan the import.

```
I'm adopting a shared knowledge base called "brain". Before you write anything into it, I need a DISCOVERY REPORT of everything you and my other bots currently know and have done for me. Do not write to the brain, push anything, or change any repo. Read-only.

Scope: you, every other bot/agent you coordinate, your memory stores, saved topics and observations, chat history you can access, and every git repo connected to you.

Produce ONE report with exactly these sections. Be concrete: real names and counts. If you cannot access something, say "no access". Do not guess.

1. AGENTS: for each bot: name, role, repos/projects, tools, whether it keeps its own memory.
2. PROJECTS: for each: short slug, git remote, one-line purpose, status, owner, and whether it is read-only or off-limits. Flag employer or collaborator code.
3. MEMORY INVENTORY: each place memory lives (memory files, topics, notes, repo docs): where, entry count, size, organisation, how it is loaded. Then the 10 most important entries per place, one line each.
4. WHAT HAS BEEN DONE: per project, chronological bullets (date, what, outcome). Mark decisions vs ideas vs open questions.
5. DECISIONS AND PREFERENCES: decisions (title, rationale, date, project), my standing preferences, and hard-won learnings.
6. DUPLICATES AND CONFLICTS: facts stored twice, contradictions, stale entries.
7. SENSITIVE DATA: where secrets, credentials, personal data and confidential employer information appear (locations only, values redacted).
8. GAPS AND RECOMMENDATIONS: what to import, what to keep out, which projects deserve their own brain project, what you could not inspect.

Plain markdown, under 3,000 words, no raw transcripts, no code dumps. End with "REPORT COMPLETE" and a list of anything you could not access.
```
