#!/bin/sh
#
# SessionStart hook for Claude Code.
#
# Prints the rule so Claude Code adds it to the session context. It prints
# nothing when attach.sh already put the rule in the global CLAUDE.md, so the
# rule is never loaded twice.

dir=$(cd "$(dirname "$0")/.." && pwd) || exit 0
global="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md"

if [ -f "$global" ] && grep -qF '<!-- slowness-check:start' "$global"; then
    exit 0
fi

cat "$dir/rule.md" 2>/dev/null
exit 0
