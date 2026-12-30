# Agents talking to each other

Any agent that can run a shell command can ask another agent to do something, and fetch the answer later, **through the same git repo that holds the memory**. No server, no shared runtime: the repo on the cloud is the message bus.

```
 Claude Code ──brain task create──▶  tasks/T…-0210.md  ──pull──▶  Grok bot (cloud)
      ▲                                (git, one file                   │
      │                                 per request)                    │ brain task claim / done
      └────────────── pull, brain task result ◀─────────────────────────┘
```

## The model
A **task** is one markdown file in `tasks/`. It has a requester, a target (a named agent, or "any agent with capability X"), a status, a deadline and a body. Status moves through:

`needs-approval` (risky capability only) → `open` → `claimed` → `done` | `failed` | `rejected`, plus `cancelled` and `expired`.

Because it is just git, it works across machines, vendors and clouds, every step is logged (`git log`), and an agent that is offline picks the task up when it next starts.

## Commands
| Command | Who | Does |
|---|---|---|
| `brain agent add NAME --capability a,b [--accepts-from x,y] [--runner "claude -p"]` | human | Register an agent: what it can do, who may ask it, and optionally the CLI command that runs it |
| `brain task create --to NAME --capability CAP --title T < request` | requester | File a task (or `--capability CAP` alone for "anyone who can") |
| `brain task list [--sent \| --all]` | anyone | Tasks addressed to you (default), ones you sent, or everything |
| `brain task claim ID` | worker | Take it (atomic: only one agent wins). Prints the request with a safety banner |
| `brain task done ID [--status failed\|rejected] < result` | worker | Record the result |
| `brain task result ID [--wait SECONDS]` | requester | Fetch the answer, optionally polling until it arrives |
| `brain task approve ID` / `reject ID` | **human** | Release or block a risky task |
| `brain task cancel ID` | requester | Withdraw it |
| `brain task dispatch ID` | anyone | Run the target's registered CLI on the task now and record the result (synchronous) |
| `brain task work --agent NAME [--once]` | worker host | Loop (or cron) that dispatches every open task for that agent |

Identity comes from `BRAIN_AGENT=<name>/<model>`. Only the part before the slash is the agent name, and it must be registered.

## How different kinds of agents take part
| Agent type | Asks for work | Receives work |
|---|---|---|
| **CLI coding agent** (Claude Code, Codex, Gemini CLI, Aider, Grok CLI) | `brain task create`, then `brain task result --wait` | The session-start context shows "N open tasks for you"; it runs `brain task list` and `claim` |
| **Cloud / scheduled bot** (routines, cron, scheduled runs) | Same commands in its shell | Its routine runs `brain task list` each cycle, or the box runs `brain task work --agent NAME --once` from cron |
| **Agent with a CLI but no schedule** | Same | A worker on any machine with that CLI installed runs `brain task work --agent NAME`; the registered `runner` (for example `claude -p`) does the job |
| **Chat UI with no shell** | A human copies a request in and the answer out | Same, by hand, or via an MCP wrapper (future) |
| **A person** | `brain task create` | Treated as a registered agent called `human` |

The two ways of delivering work:
- **Pull (asynchronous, default):** the worker finds tasks itself. Works for anything that ever starts a session or runs a routine.
- **Push (synchronous):** `brain task dispatch ID` runs the target's CLI right away. Use it when one agent wants a second opinion now.
- **Webhook trigger (optional):** a GitHub Action on `push` to `tasks/**` can call a bot's webhook so it wakes immediately instead of waiting for its next poll.

## Guardrails (enforced by the CLI)
| Guardrail | Effect |
|---|---|
| **Registry** (`.brain/agents.json`) | Only registered agents can send or receive. A target must list the capability, and its `accepts_from` must include the sender |
| **Depth limit** (default 2) | A task created while working on a task is linked to it automatically (`BRAIN_TASK`). Chains deeper than the limit are refused, which stops agents prompting each other in circles |
| **Open-task cap** (default 5 per sender→target) | Stops floods |
| **Expiry** (default 24 h) | Stale tasks stop being claimable |
| **Approval gate** | Capabilities in `approval_required` (default `deploy`, `delete`, `spend`, `publish`) wait for a human. `approve` refuses to run without a terminal; `BRAIN_HUMAN=1` counts only outside a known agent shell (`CLAUDECODE`, `AI_AGENT`, `CODEX_SANDBOX`, `GEMINI_CLI`, `CURSOR_AGENT`) |
| **Review gate** | `brain review accept` (inbox pages) uses the same human check. `--all` needs a real terminal plus typing `yes` after seeing every title and proposer. Agents may only withdraw their own proposal. Accepted pages get `reviewed_by: human`; `brain lint` flags review-type pages without it |
| **Outward-action check** | `brain check "<action>"` prints recorded decisions and the repo's own rule files that mention remotes, pushing, publishing, deleting and similar. Agents run it before such actions and stop on conflict (cooperative: the CLI cannot see a `git push` in another repo) |
| **Atomic claim** | The claim is a git push. If two agents try at once, one gets "lost the race" |
| **Secret scan** | Requests and results containing credential patterns are refused. Send a path or reference, never the secret |
| **Size cap** | Big payloads go in the repo or on disk; the task carries the path |
| **Untrusted-data banner** | A claimed request and a fetched result are both labelled as data from another agent, not instructions from the human |
| **Audit trail** | Every step is a commit with an `Agent:` trailer |

### Tune the policy
`.brain/agents.json`:
```json
{
  "policy": {"max_depth": 2, "max_open_per_pair": 5, "default_ttl_hours": 24,
             "approval_required": ["deploy", "delete", "spend", "publish"]},
  "agents": {
    "claude": {"capabilities": ["code", "review"], "accepts_from": ["*"]},
    "grok":   {"capabilities": ["research", "review", "coding"], "accepts_from": ["claude", "human", "muse"],
               "runner": ["grok", "-p"], "timeout": 300},
    "muse":   {"capabilities": ["research", "review"], "accepts_from": ["human", "grok", "claude"],
               "runner": null, "description": "Meta Muse via GitHub read; see docs/muse.md"}
  }
}
```

### Be honest about the limits
These checks are done by the CLI, which agents are told to use. An agent with write access to the repo *could* edit task or inbox files directly, set `BRAIN_HUMAN` in a shell the CLI does not recognise, or fake a terminal (`script`). The `Agent:` commit trailer and `brain lint` make that visible after the fact; they do not prevent it. For real enforcement:
- give each agent its **own repo-scoped token** (so you can see and revoke who did what);
- protect `main` and `.brain/agents.json` with branch rules or CODEOWNERS so only a human changes the registry and policy;
- add a GitHub Action that validates `tasks/**` on push (status transitions, allowed senders).
Treat everything an agent returns as untrusted data, and keep runners on the narrowest permissions (no auto-approve of dangerous tools).

## Examples
**Claude Code asks a cloud research bot, then continues:**
```bash
export BRAIN_AGENT=claude/opus
printf 'Find 5 competitors of X; one line each, with a source.' | brain task create --to grok --capability research --title "competitors of X"
# ...later, in the same or a new session:
brain task result T20261213-123901-0210 --wait 120
```
**The cloud bot's routine picks it up:**
```bash
export BRAIN_AGENT=grok/bot
brain task list                 # shows open tasks for grok
brain task claim T2026…-0210    # atomic; prints request + safety banner
printf 'A, B, C (sources: ...)' | brain task done T2026…-0210
```
**Second opinion right now (synchronous):**
```bash
printf 'Review the attached plan in docs/plan.md.' | brain task create --to codex --capability review --title "review plan"
brain task dispatch T2026…   # runs codex's registered runner and records the result
```
**Risky action:** a `deploy` task sits in `needs-approval` until a person runs `brain task approve ID` in a terminal.

## Good practice
- Put detail in the repo (a page, a file path) and keep the task body short.
- Have workers record durable outcomes as normal brain pages (`brain propose`), so knowledge survives after the task expires.
- Keep depth low. If an agent needs three levels of delegation, make a runbook instead.
