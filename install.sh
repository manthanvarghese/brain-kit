#!/usr/bin/env bash
# brain-kit installer. Safe to re-run. Run it from inside your clone of this repo.
#   ./install.sh              full setup (CLI, skill, global pointer, Claude Code hook)
#   ./install.sh --no-hook    skip the Claude Code SessionStart hook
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
need git; need python3
python3 - <<'PY' || { echo "need Python 3.9+ with SQLite FTS5" >&2; exit 1; }
import sys, sqlite3
assert sys.version_info >= (3, 9)
sqlite3.connect(":memory:").execute("create virtual table t using fts5(x)")
PY

echo "Installing brain from $HERE"
chmod +x "$HERE/bin/brain" "$HERE/.githooks/pre-commit"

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

python3 "$HERE/bin/brain" reindex >/dev/null
cat <<DONE

Done. Next:
  1. Register a project:   brain new-project my-app --path ~/code/my-app --remote you/my-app --summary "what it is"
  2. Open your LLM tool in that folder. It gets the project context at session start.
  3. Make this repo PRIVATE on GitHub and push it so your bots and other machines can use it (see README).
DONE
