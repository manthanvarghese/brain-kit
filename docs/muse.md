# Meta Muse and brain

Muse runs in Meta's cloud. It does not run the `brain` CLI on your Mac. It reaches your knowledge base through **GitHub** (and relays writes through **Rickytx**, your Grok brain writer).

## 1. GitHub connector (read)

1. In Muse, add a **GitHub** connector (directory or custom) with access to your **private** repo `manthanvarghese/brain`.
2. Scope: **read** is enough to search and read markdown. Do not give Muse git credentials or a push token unless you deliberately change the single-writer setup.
3. Muse should read these first on a brain-heavy task:
   - `AGENTS.md` (rules and page format)
   - `projects/<slug>/project.md` for the project you care about
   - Latest `projects/<slug>/handovers/*.md` or `global/handovers/*.md`
4. Treat `index.md` and `brain.db` as generated; they may be missing on GitHub (gitignored). Search `projects/` and `global/` instead.

Snapshots go stale. Before relying on a page, Muse should re-fetch it from GitHub (or ask you to confirm nothing changed).

## 2. Register Muse in the brain (on your machine)

After `./install.sh`, `muse` is registered in `.brain/agents.json` with capabilities `research` and `review`, no CLI runner. Identity in commits and proposals is still `BRAIN_AGENT=muse/<variant>` when a human or another agent files on Muse's behalf.

To refresh manually:

```bash
brain agent add muse \
  --capability research,review \
  --accepts-from human,grok,claude \
  --description "Meta Muse; reads brain via GitHub; proposals via Rickytx relay"
```

## 3. Write path (relay, not direct push)

Recorded policy: **Rickytx remains the default brain writer** on the Grok box. Muse does not push to `brain` unless you explicitly change that decision.

When Muse learns or decides something that belongs in the brain:

1. **Preferred:** Send a structured proposal to **Rickytx** (Grok bot), for example:
   - type: `decision` | `learning` | `preference` | `handover` | …
   - project slug (or `global`)
   - title and one-line summary (under 200 characters)
   - short body (markdown)
2. Rickytx runs `brain propose` or writes learnings/handovers with `BRAIN_AGENT=grok/rickytx`.
3. **You** run `brain review` in your own terminal to accept decisions and preferences.

From Claude Code or Grok Build you can also:

```bash
export BRAIN_AGENT=claude/opus   # or grok/…
printf '<body>' | brain task create --to grok --capability research --title "…" < request.txt
```

Paste Muse's findings into the task body when Muse cannot call the CLI.

## 4. Paste prompt for Muse

Use this in Muse custom instructions or at the start of a project chat (replace nothing unless your repo name differs):

```
You share a knowledge base called "brain" (private GitHub repo manthanvarghese/brain).

READ
- Use your GitHub connector to read AGENTS.md and the relevant projects/<slug>/ pages.
- Before assuming a fact about a project, search that repo; do not guess.
- Never put secrets, tokens, employer-confidential material, or raw chat transcripts in the brain.

WRITE
- You do not push to brain yourself unless I explicitly tell you to.
- When you decide or learn something others need, send Rickytx (my Grok bot) a proposal:
  type, project slug, title, one-line summary, short body.
- End substantive work with a handover: what was done, what is next, open questions.

MEMORY
- Keep Muse-only persona and style in Muse memory.
- Anything another LLM or bot would need lives in brain (via Rickytx).
```

## 5. What Muse is not (today)

- No `brain context` injection at Muse session start (cloud UI). Muse must read `AGENTS.md` and recent handovers from GitHub.
- No `brain task dispatch` runner for Muse (no `muse -p` on your PATH). Tasks *to* Muse are coordinated in chat or by you forwarding task bodies from `brain task show ID`.
- brain-kit has **no HTTP/OpenAPI server** for a Muse Custom Connector to the CLI. GitHub read + Rickytx relay is the supported path.

## 6. Revisit full write access

If you want Muse to push or open PRs on `brain` itself, that is a deliberate policy change: propose an updated decision in brain (superseding read-only Muse policy), register a write-capable GitHub token in Muse's credential store, and narrow what Muse may change (for example proposals only under `inbox/`).