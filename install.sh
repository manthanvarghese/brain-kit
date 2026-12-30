#!/usr/bin/env bash
# brain-kit installer. Safe to re-run. Run it from inside your clone of this repo.
#   ./install.sh              full setup (CLI, skill, pointers, Claude + Grok session hooks)
#   ./install.sh --no-hook    skip Claude Code SessionStart hooks (Grok hooks still install)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK=1
for a in "$@"; do
  case "$a" in
    --no-hook) HOOK=0 ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

say() { printf '  %s\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "missing required tool: $1" >&2; exit 1; }; }
has_agent() {
  python3 - "$HERE/.brain/agents.json" "$1" <<'PY'
import json, os, sys
path, name = sys.argv[1:]
data = json.load(open(path)) if os.path.exists(path) else {}
sys.exit(0 if name in data.get("agents", {}) else 1)
PY
}
need git; need python3
python3 - <<'PY' || { echo "need Python 3.9+ with SQLite FTS5" >&2; exit 1; }
import sys, sqlite3
assert sys.version_info >= (3, 9)
sqlite3.connect(":memory:").execute("create virtual table t using fts5(x)")
PY

echo "Installing brain from $HERE"
chmod +x "$HERE/bin/brain" "$HERE/bin/brain-grok-session-hook" "$HERE/.githooks/pre-commit"

# 1. CLI on PATH
mkdir -p "$HOME/.local/bin"
ln -sf "$HERE/bin/brain" "$HOME/.local/bin/brain"
say "CLI: ~/.local/bin/brain -> $HERE/bin/brain"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) say "NOTE: add ~/.local/bin to your PATH" ;; esac

# 2. git repo, commit identity, pre-commit secret/lint hook
git -C "$HERE" rev-parse --git-dir >/dev/null 2>&1 || git -C "$HERE" init -q -b main
git -C "$HERE" config core.hooksPath .githooks
git -C "$HERE" config user.name  >/dev/null 2>&1 || git -C "$HERE" config user.name  "brain"
git -C "$HERE" config user.email >/dev/null 2>&1 || git -C "$HERE" config user.email "brain@localhost"
say "git: pre-commit lint and secret scan enabled"

# 3. skill (Claude Code and Grok both read ~/.claude/skills)
mkdir -p "$HOME/.claude/skills"
ln -sfn "$HERE/skills/brain" "$HOME/.claude/skills/brain"
say "skill: ~/.claude/skills/brain"

# 4. global pointer, appended once
CMD="$HOME/.claude/CLAUDE.md"
if [ -f "$CMD" ] && grep -q "brain-kit" "$CMD"; then
  say "pointer: already in ~/.claude/CLAUDE.md"
else
  cat >> "$CMD" <<PTR

<!-- brain-kit -->
My shared knowledge base is \`$HERE\` (read its \`AGENTS.md\`).
At the start of every session, if you do not already see a "# brain:" block in your context, run \`brain context\`. Some tools do not inject it automatically.
Run \`brain search\` before assuming anything about a project. Use \`brain propose\` for new decisions, learnings and preferences (set \`BRAIN_AGENT=<tool>/<model>\`), and propose a \`handover\` before ending a session.
<!-- /brain-kit -->
PTR
  say "pointer: added to ~/.claude/CLAUDE.md"
fi

# 5. Claude Code SessionStart hook (backs up settings.json first)
if [ "$HOOK" = 1 ]; then
  python3 - "$HOME/.claude/settings.json" "$HERE/bin/brain" <<'PY'
import json, os, shutil, sys
path, cli = sys.argv[1], sys.argv[2]
os.makedirs(os.path.dirname(path), exist_ok=True)
data = json.load(open(path)) if os.path.exists(path) else {}
entries = data.setdefault("hooks", {}).setdefault("SessionStart", [])
if any(h.get("command") == cli and "context" in h.get("args", [])
       for e in entries for h in e.get("hooks", [])):
    print("  hook: already installed")
else:
    if os.path.exists(path):
        shutil.copy(path, path + ".bak-brain")
    hook = {"type": "command", "command": cli, "args": ["context", "--hook"], "timeout": 10}
    for m in ("startup", "resume", "clear", "compact"):
        entries.append({"matcher": m, "hooks": [dict(hook)]})
    json.dump(data, open(path, "w"), indent=2)
    open(path, "a").write("\n")
    print("  hook: SessionStart added (backup: settings.json.bak-brain)")
PY
else
  say "hook: skipped (--no-hook)"
fi

# 6. Grok Build SessionStart (matchers new/load; outputs JSON systemMessage)
GROK_HOOK="$HERE/bin/brain-grok-session-hook"
mkdir -p "$HOME/.grok/hooks" "$HOME/.grok/rules"
python3 - "$HOME/.grok/hooks/brain.json" "$GROK_HOOK" <<'PY'
import json, os, sys
path, cmd = sys.argv[1], sys.argv[2]
entry = {"type": "command", "command": cmd, "timeout": 15}
data = {"hooks": {"SessionStart": [
    {"matcher": "new", "hooks": [dict(entry)]},
    {"matcher": "load", "hooks": [dict(entry)]},
]}}
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
print("  grok hook: SessionStart (new, load) ->", path)
PY
RULE="$HOME/.grok/rules/brain.md"
if [ -f "$RULE" ] && grep -q "brain-kit" "$RULE"; then
  say "grok rule: already in ~/.grok/rules/brain.md"
else
  cat >"$RULE" <<RULE
<!-- brain-kit -->
# brain (shared knowledge base)

Knowledge lives in \`$HERE\` (read its \`AGENTS.md\`).

If you do not see a \`# brain:\` block in context, run \`brain context\` (SessionStart should inject it via \`~/.grok/hooks/brain.json\`).

When proposing pages, set \`BRAIN_AGENT=grok/<model>\`. End sessions with a \`handover\` proposal. Never run \`brain review accept\`.
<!-- /brain-kit -->
RULE
  say "grok rule: ~/.grok/rules/brain.md"
fi

# 7. Default grok agent (brain task dispatch via grok -p)
if has_agent grok; then
  say "agent: grok already registered (preserving its settings)"
elif command -v grok >/dev/null 2>&1; then
  GROK_BIN="$(command -v grok)"
  "$HERE/bin/brain" agent add grok \
    --capability research,review,coding \
    --accepts-from claude,human,muse \
    --runner "$GROK_BIN -p" \
    --timeout 300 \
    --description "Grok Build / Grok CLI (headless via grok -p)" >/dev/null
  say "agent: grok registered (runner: $GROK_BIN -p)"
else
  say "agent: grok skipped (grok not on PATH; brain agent add grok --runner \"grok -p\" ...)"
fi

# 8. Meta Muse (cloud; GitHub read + Rickytx relay — see docs/muse.md)
if has_agent muse; then
  say "agent: muse already registered (preserving its settings)"
else
  "$HERE/bin/brain" agent add muse \
    --capability research,review \
    --accepts-from human,grok,claude \
    --description "Meta Muse; reads brain via GitHub connector; proposals via Rickytx relay" >/dev/null
  say "agent: muse registered (see docs/muse.md)"
fi

python3 "$HERE/bin/brain" reindex >/dev/null
cat <<DONE

Done. Next:
  1. Register a project:   brain new-project my-app --path ~/code/my-app --remote you/my-app --summary "what it is"
  2. Open your LLM tool in that folder. It gets the project context at session start.
  3. Make this repo PRIVATE on GitHub and push it so your bots and other machines can use it (see README).
DONE
