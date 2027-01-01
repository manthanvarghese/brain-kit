# brain-kit

**One shared memory for all your projects and all your LLMs.**

You use Claude, Grok, ChatGPT-style bots, coding agents. Each one keeps its own private memory. Your project knowledge ends up scattered across tools, and when you switch tools (they change every few months) you start from zero.

brain-kit gives you **one git repo of plain markdown** that every tool reads from and writes to, the way a team shares one code repo. Any LLM that can run a shell command can use it. Switching LLMs costs nothing, because the memory is yours, not theirs.

---

## The idea in 60 seconds

```
   Claude Code      Grok bots      Codex / Gemini / others
        \               |                  /
         \              |                 /
          +----  `brain` CLI  ------------+      <- one tiny Python script, stdlib only
                       |
              +--------+---------+
              |  your private    |    markdown pages with frontmatter,
              |  git repo (brain)|    one fact per file, full git history
              +------------------+
```

- **Source of truth:** markdown files in a git repo. Readable, diffable, editable by hand, portable to any LLM.
- **Fast search:** a local SQLite full-text index, rebuilt automatically from the files. Delete it any time.
- **Token-efficient:** agents load a small slice (project summary, last handover, one-line page list), then open full pages only when needed.
- **Human in the loop:** agents *propose* decisions and preferences into an inbox. You accept or reject. Low-risk notes (learnings, handovers) go straight in.
- **Many agents, one writer or many:** every fact is its own file, so two bots rarely conflict. Git does the rest.

## What problem does each piece solve?

| Problem | What brain-kit does |
|---|---|
| Every LLM tool has its own silo | One repo all of them read and write |
| Context windows fill up with old notes | Progressive disclosure: summary first, full page on demand |
| A new session forgets yesterday | A `handover` page is written at the end and loaded at the start |
| Agents pollute memory with wrong "facts" | Human-only review inbox, duplicate detection, secret scanner, provenance on every page |
| "Where did we decide that?" | `brain search`, plus git history shows who wrote what and when |
| Copying a wiki skill into every repo | One global skill and one session hook; repos stay clean |
| Agents inventing new projects | `brain suggest-project`: they ask, you approve |
| Agents need to choose tools and repeat work consistently | **Toolbox and playbooks**: searchable tool entries and workflows, with a short pointer at session start |

## Quickstart (5 minutes)

Requirements: `git`, Python 3.9+ (macOS and Linux; on Windows use WSL).

1. **Make your own private copy.** Click **Use this template** at the top of this page and create a **private** repo, for example `brain`. (Your knowledge goes in it, so it must be private. Do not fork this repo publicly and commit to it.)
2. **Clone and install:**
   ```bash
   git clone https://github.com/<you>/brain ~/brain
   cd ~/brain && ./install.sh
   ```
3. **Register a project** (once per project):
   ```bash
   brain new-project my-app --path ~/code/my-app --remote you/my-app --summary "What it is in one line"
   ```
4. **Open your LLM tool in that project's folder.** It receives the project context at session start. Work normally.
5. **Tell the agent to wrap up** ("write a handover"). The next session, on any LLM, starts from it.
6. **Now and then:** `brain review` to accept or reject what agents proposed.

### What `install.sh` changes on your machine
It is safe to re-run, and nothing is deleted.
- Symlinks `~/.local/bin/brain` to the CLI in this repo.
- Symlinks `~/.claude/skills/brain` (Claude Code and Grok both read `~/.claude/skills`).
- Appends a short pointer block to `~/.claude/CLAUDE.md` (marked `brain-kit`, so you can remove it).
- Adds a Claude Code `SessionStart` hook to `~/.claude/settings.json`, after saving `settings.json.bak-brain`. Skip with `./install.sh --no-hook`.
- Enables a git pre-commit check in this repo that blocks secrets and malformed pages.
- Adds Grok and Muse task agents only when absent; rerunning the installer preserves their existing settings. New registrations create local brain commits and may sync when a remote is configured.

## How it works

### Folder layout
```
brain/
  AGENTS.md          the contract every LLM reads (CLAUDE.md is a symlink to it)
  global/            cross-project preferences, learnings, entities and specs
  projects/<slug>/   decisions/ specs/ learnings/ concepts/ entities/ sources/ analyses/ handovers/
  inbox/             proposals waiting for your review
  skills/brain/      the skill your LLM tool loads
  bin/brain          the CLI (Python, standard library only)
  .brain/registry.json   maps a repo's git remote or folder to a project slug
```
`index.md` files and the search database are generated and gitignored.

### A page
```markdown
---
id: my-app/decisions/use-postgres
type: decision
title: Use Postgres
summary: Chose Postgres over SQLite for concurrent writes and JSON columns.
project: my-app
tags: [database]
status: active          # active | superseded | draft
confidence: high        # high | medium | low
created: 2026-01-15
updated: 2026-01-15
sources: [chat:claude-code:2026-01-15]
author: claude-code/opus
---
## TL;DR
Postgres. SQLite could not handle the two background workers.
## Context
...
```
Types: `decision`, `spec`, `learning`, `preference`, `concept`, `entity`, `source`, `analysis`, `handover`, `project`.

### What an agent sees at session start
About 1,500 tokens, never whole pages:
```
# brain: project `my-app`
Rules: before any outward-facing action run `brain check "<action>"` and obey it; never accept inbox items ...
demo app
## Last handover  (what was done, what is next)
## Pages (newest first; `!` = needs review)
- [[my-app/decisions/use-postgres]] decision 2026-01-15 - db choice
## Preferences (global)
Inbox: 2 item(s) waiting for the human's review (proposed by claude/opus x2). Agents never accept them; tell the human.
```
Then it runs `brain search` and `brain get` when it needs detail. The context includes a pointer to the toolbox and playbooks rather than loading their full instructions.

### Toolbox and playbooks
Tools are `entity` pages tagged `toolbox`: when to use them, how to access them, inputs and outputs, limits, verification and owner. Reusable workflows are `spec` pages tagged `playbook`; scheduled operational workflows remain `runbook` specs. Agents search for the task, open the relevant pages, check tool availability, and verify the result. New entities and specs go through human review. See [the toolbox and playbook guide](docs/toolbox-and-playbooks.md) for the page fields and maintenance workflow.

### The write path (the part that keeps memory clean)
```
agent: brain propose --type decision ...
   |-- secret scan (refuses keys and tokens)
   |-- duplicate check (similar title in same project and type?)
   |-- learning / handover / source / analysis  -> written straight in
   `-- decision / preference / spec / concept / entity -> inbox/ for you
you:   brain review            (list, with who proposed each item)
       brain review accept NAME | reject NAME   (human only, in your own terminal)
       brain review accept --all [--project P] [--author A]   (lists them, asks you to type yes)
```
Every write is a git commit with an `Agent:` trailer, and pushes automatically if you have a remote.

### Runbooks (reusable workflows)
A repeatable job, like "sync my saved posts every two weeks" or "weekly release checklist", is a `spec` page tagged `runbook`: trigger, steps, owner, current state. Any agent finds it with `brain search "runbook"`, runs it, and writes a handover with the new state. Bulky data stays where it lives; the brain holds the summary, runbook and path.

## Agents talking to each other
The same repo is a message bus. One agent files a **task** (a markdown file) asking another agent, or "anyone who can do X", to do something; the other claims it, does it, and records the result; the first fetches it. It works across vendors and clouds because it is just git, and it is guard-railed: registered agents only, depth limit, expiry, human approval for risky capabilities, secret scanning, atomic claims. See [docs/agent-communication.md](docs/agent-communication.md).
```bash
printf 'Find 5 competitors of X' | BRAIN_AGENT=claude/opus brain task create --to grok --capability research --title competitors
BRAIN_AGENT=claude/opus brain task result T2026... --wait 120
```

## Commands

| Command | Does |
|---|---|
| `brain context [--project P] [--budget N]` | The slice an agent loads at session start |
| `brain search "words" [--all] [--type T]` | Ranked search (title, summary and tags weigh most) |
| `brain get ID [--full \| --section NAME]` | Summary by default; full page on request |
| `brain list [--stale] [--type T]` | List pages, or ones overdue for review |
| `brain propose --type T --title ... --summary ...` | Add knowledge (body on stdin) |
| `brain review [accept\|reject NAME \| accept --all]` | Your inbox (accepting is human-only; agents can list and withdraw their own) |
| `brain check "action" [--project P]` | Decisions and repo rules to obey before an outward-facing action (remote, push, publish, delete) |
| `brain new-project SLUG --path DIR --remote owner/repo` | Register a project |
| `brain suggest-project SLUG --summary ... --reason ...` | What agents use instead of creating projects |
| `brain import-wiki DIR --project P` | Bring in an existing markdown wiki (copy only) |
| `brain import-memory` | Queue Claude Code memory files for review |
| `brain agent add NAME --capability a,b [--runner CMD]` | Register an agent (who can do what, and who may ask) |
| `brain task create / list / claim / done / result / dispatch / work` | Agent-to-agent requests over git (see above) |
| `brain lint [--fast]` | Schema, secrets, broken links, stale and duplicate pages |
| `brain log` | Recent history (it is just `git log`) |

## Using it with several bots or machines

Put the repo on a **private** GitHub repo and give each machine or bot a **repo-scoped** credential. Full steps in [docs/multi-bot.md](docs/multi-bot.md), including copy-paste prompts for your bots. Short version:
- Cloud bots clone the repo and run `python3 <clone>/bin/brain ...`.
- Simplest safe pattern: **one bot is the single writer** and the others send it proposals. Add per-bot tokens later if you need to.
- Tools without auto-injected context use the pointer in `~/.claude/CLAUDE.md` or Grok rules/hooks from `install.sh`; they may also run `brain context` at session start.

## Compatibility
| Tool | Works how |
|---|---|
| Claude Code | Skill, global pointer and SessionStart hook (context injected automatically) |
| Grok Build / Grok CLI | Skill, pointer, `~/.grok/rules/brain.md`, and `SessionStart` hooks (`install.sh` writes `~/.grok/hooks/brain.json`; matchers `new`/`load`). Optional `brain task dispatch` via registered `grok -p` runner. |
| Meta Muse | GitHub connector on your private `brain` repo (read); write via Rickytx relay. Registered as `muse` in `agents.json`. [docs/muse.md](docs/muse.md) |
| Anything with a shell (Codex, Gemini CLI, Aider, cloud bots) | Point it at `AGENTS.md`; it calls the CLI |
| Chat UIs with no shell | Paste the output of `brain context` and `brain get`. An MCP wrapper is a good future addition |

## Privacy and safety
- Your brain repo **must be private**. It holds your decisions and context.
- `brain lint` and `propose` block common secret patterns (cloud keys, `sk-`, `ghp_`, private keys, `password=`). It is a safety net, not a guarantee. Never put credentials, employer-confidential material or raw chat transcripts in the brain.
- Pages record the author tool and model, and git records every change. Nothing is deleted silently: old decisions are marked `superseded`.
- Keep bots on the least access they need (repo-scoped token, Contents read and write only).

## FAQ
**Why git and markdown, not a vector database?** Text survives any change of LLM and embeddings do not. Git gives you history, diffs, review and collaboration for free. At personal and small-team scale, BM25 plus one-line summaries is cheaper and simpler than embeddings.
**Does it replace my tool's built-in memory?** No. Keep tool memory for persona and style. Anything another tool or person would need goes in the brain.
**Can a team share one?** Yes: shared private repo, branches or PRs for review. Start with one writer per project.
**What if two bots write at once?** Each fact is one file and indexes are generated, so conflicts are rare. Writes pull with rebase before pushing.
**How do I leave?** It is a folder of markdown. Delete the symlinks and the `brain-kit` block in `~/.claude/CLAUDE.md`.

## Limitations
No built-in embedding search, no MCP server yet, agent-to-agent guardrails are enforced by the CLI (not by GitHub; see the docs for hardening), no Windows (WSL works), and the review inbox needs a human to clear it.

## Contributing
Issues and PRs welcome. The CLI is a single file (`bin/brain`); keep it standard-library only.

## License
MIT. See [LICENSE](LICENSE).
