# Using brain with several bots and machines

## 1. Put the repo on GitHub (private)
```bash
cd ~/brain
gh repo create brain --private --source . --remote origin --push
```
Never make it public.

## 2. Give each bot or machine access (repo-scoped)
**Fine-grained personal access token (works for any bot that can set an environment variable):**
1. GitHub, Settings, Developer settings, Personal access tokens, Fine-grained tokens, Generate new token.
2. Repository access: **Only select repositories**, pick your `brain` repo.
3. Permissions: **Contents: Read and write** (Metadata read-only is added automatically). Nothing else.
4. Set an expiry and a reminder to renew it. Use a separate token per bot so you can revoke one.
5. Give it to the bot as a secret, for example `GITHUB_TOKEN`. Never paste it into a prompt or a file in the repo.
6. Test: `git ls-remote https://x-access-token:$GITHUB_TOKEN@github.com/<you>/brain.git`

For a bot that only needs to read, use **Contents: Read-only**. A **deploy key** (SSH, one repo, write access optional) also works.

## 3. Choose a writing pattern
- **Single writer (recommended to start):** one bot pushes. Others message it proposals. Fewest tokens to manage.
- **Many writers:** each bot has its own token and runs `git pull --rebase --autostash` before a batch. Writes push automatically.

## 4. Prompt for the main bot
Replace `<you>` and `<name>`.
```
I'm adopting a shared knowledge base called "brain" (https://github.com/<you>/brain, private, git).

SETUP (once per environment)
1. Clone it: `git clone https://x-access-token:$GITHUB_TOKEN@github.com/<you>/brain ~/brain` (or `git pull --rebase --autostash` if already cloned).
2. Read ~/brain/AGENTS.md fully. It defines the layout, page format and rules.
3. The CLI is `python3 ~/brain/bin/brain` (standard library only). Set BRAIN_AGENT=<tool>/<name> so commits show who wrote what.

EVERY SESSION
- Start: `git -C ~/brain pull --rebase --autostash`, then `python3 ~/brain/bin/brain context --project <slug>` for the repo you are working in.
- Before assuming anything about a project: `brain search "<words>"` (add --all for other projects), then `brain get <id>`; use --full only when needed.
- When a decision is made, something is learned the hard way, or I state a preference: `printf '<body>' | brain propose --type <decision|learning|preference|spec|concept|entity> --title "..." --summary "one line under 200 chars" --project <slug>`. Learnings are saved directly; the rest wait in inbox/ for my review. If it reports a duplicate, edit that page instead.
- Before ending: propose a `handover` with a `## TL;DR` (done, next, open questions).
- Writes push automatically. Never force-push.

NEW PROJECTS: never create one. Run `brain suggest-project <slug> --summary "..." --reason "..."` and tell me.

RULES: no secrets, tokens, confidential employer content or raw chat transcripts in the brain. Never delete or silently overwrite a page; mark old decisions superseded. Do not edit generated index.md.
```

## 5. Short prompt for the other bots (single-writer pattern)
```
We share a knowledge base called "brain", managed by <main bot>. You do not push to it.
- Before assuming anything about a project, ask <main bot> or search it read-only.
- When you decide or learn something others need, message <main bot> a proposal: type, project slug, title, one-line summary under 200 characters, short body.
- Keep your own memory for persona and style only. Bulky files stay where they are; send the path and a summary.
- Send no secrets, finance figures, confidential employer content, or chat transcripts.
- Before you finish a task, send <main bot> a short handover: what was done, what is next.
```

## 6. Bring in what each bot already knows
Ask the main bot for a **read-only discovery report** first (agents, projects, memory inventory, decisions and preferences, duplicates and conflicts, and where sensitive data lives, without values). Use it to decide what goes in, what stays in the bot's own memory, and what stays out. See [discovery-prompt.md](discovery-prompt.md).

## Tips
- Generated `index.md` and `brain.db` are gitignored, so pulls stay clean.
- Run `brain review` regularly. Proposals pile up in `inbox/` until a human accepts them.
- Verify, do not trust, what a bot reports about a project. Have it check imported pages against its own memory and send corrections.
