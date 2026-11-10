#!/bin/bash
# Give fclaude (the fos-exp-ai Claude seat) its own claude-mem store, separate
# from plain `claude`. Safe to re-run; run it again after re-setting up fos-exp-ai.
#
# fclaude sets CLAUDE_CONFIG_DIR=~/.fos-exp-ai/claude, so plugins installed in
# ~/.claude do not load there. Two variables keep the stores apart:
#   CLAUDE_MEM_DATA_DIR    - where the database lives
#   CLAUDE_MEM_WORKER_PORT - must be pinned too: on Linux the default port is
#                            37700 + uid%100 for every data dir, so without it
#                            fclaude's hooks find plain claude's worker (37736)
#                            and write into the shared ~/.claude-mem database.
#
# The memory observer must also reach models through the fos-exp-ai gateway: fclaude
# has no Claude subscription login, and claude-mem never inherits ANTHROPIC_* from
# the parent process; it reads them only from the .env next to its settings.json.
# That .env holds a copy of ~/.fos-exp-ai/token, so re-run this after `fclaude login`.
set -euo pipefail

FC_HOME="$HOME/.fos-exp-ai"
FC_CONFIG="$FC_HOME/claude"
MEM_DIR="$FC_HOME/claude-mem"
MEM_PORT="${FCLAUDE_MEM_PORT:-37746}"
MEM_MODEL="${FCLAUDE_MEM_MODEL:-mimo-v2.6-flash}"

if [ ! -d "$FC_CONFIG" ]; then
    echo "fclaude-claude-mem: $FC_CONFIG not found, run fclaude setup first; skipping"
    exit 0
fi

export CLAUDE_CONFIG_DIR="$FC_CONFIG"
if ! claude plugin list 2>/dev/null | grep -q 'claude-mem@thedotmack'; then
    claude plugin marketplace add thedotmack/claude-mem
    claude plugin install claude-mem@thedotmack
fi

mkdir -p "$MEM_DIR"
gateway=$(head -n 1 "$FC_HOME/gateway" 2>/dev/null | tr -d ' \t\r')
token=$(head -n 1 "$FC_HOME/token" 2>/dev/null | tr -d ' \t\r')
if [ -n "$gateway" ] && [ -n "$token" ]; then
    (umask 077; printf 'ANTHROPIC_BASE_URL=%s\nANTHROPIC_AUTH_TOKEN=%s\n' "${gateway%/}" "$token" > "$MEM_DIR/.env")
else
    echo "fclaude-claude-mem: no gateway or token in $FC_HOME yet (run fclaude login); observer will not authenticate"
fi

# Merge the variables into fclaude's settings.json env block, and the full set
# into claude-mem's own settings.json for that store (created if missing).
python3 - "$FC_CONFIG/settings.json" "$MEM_DIR/settings.json" "$MEM_DIR" "$MEM_PORT" "$MEM_MODEL" <<'EOF'
import json, os, sys
fc_settings, mem_settings, mem_dir, port, model = sys.argv[1:]
want = {"CLAUDE_MEM_DATA_DIR": mem_dir, "CLAUDE_MEM_WORKER_PORT": port}
mem_want = {**want, "CLAUDE_MEM_PROVIDER": "claude", "CLAUDE_MEM_CLAUDE_AUTH_METHOD": "gateway", "CLAUDE_MEM_MODEL": model}

def save(path, doc):
    with open(path, "w") as f:
        json.dump(doc, f, indent=2)
        f.write("\n")

doc = json.load(open(fc_settings)) if os.path.exists(fc_settings) else {}
doc.setdefault("env", {}).update(want)
doc.setdefault("enabledPlugins", {})["claude-mem@thedotmack"] = True
save(fc_settings, doc)

mem = json.load(open(mem_settings)) if os.path.exists(mem_settings) else {}
env = mem.get("env")
target = env if isinstance(env, dict) and any(k.startswith("CLAUDE_MEM_") for k in env) else mem
target.update(mem_want)
save(mem_settings, mem)
os.chmod(mem_settings, 0o600)
EOF

echo "fclaude-claude-mem: store $MEM_DIR, worker port $MEM_PORT, observer $MEM_MODEL via gateway (restart open fclaude sessions)"
