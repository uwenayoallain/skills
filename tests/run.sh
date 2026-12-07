#!/usr/bin/env bash
#
# Tests for the skills in this repository. No dependencies beyond bash.
#
#   bash tests/run.sh

set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ALWAYS_ON="$ROOT/always-on/slowness-check"
ATTACH="$ALWAYS_ON/attach.sh"
HOOK="$ALWAYS_ON/slow-tool-hook.sh"
SESSION="$ALWAYS_ON/session-rule.sh"
INSTALL="$ROOT/install.sh"

PASSED=0
FAILED=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

pass() {
    PASSED=$((PASSED + 1))
    printf '  ok    %s\n' "$1"
}

fail() {
    FAILED=$((FAILED + 1))
    printf '  FAIL  %s\n' "$1"
    [ -n "$2" ] && printf '        %s\n' "$2"
    return 0
}

check() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then pass "$name"; else fail "$name" "command failed: $*"; fi
}

check_not() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then fail "$name" "command should have failed: $*"; else pass "$name"; fi
}

equals() {
    if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected '$3', got '$2'"; fi
}

contains() {
    case "$2" in
        *"$3"*) pass "$1" ;;
        *) fail "$1" "'$3' not found in: $2" ;;
    esac
}

# Every test gets an empty home directory, so no real config is touched.
new_home() {
    HOME="$(mktemp -d "$WORK/home.XXXXXX")"
    export HOME
    unset CLAUDE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME XDG_CONFIG_HOME \
        OPENCODE_CONFIG_DIR COPILOT_HOME PI_CODING_AGENT_DIR KIRO_HOME
}

count() {
    grep -cF -- "$1" "$2" 2>/dev/null || true
}

echo "attach.sh"

new_home
mkdir -p "$HOME/.claude" "$HOME/.codex"
printf '# Mine\n\nKeep this.\n' > "$HOME/.claude/CLAUDE.md"
out="$(bash "$ATTACH")"
contains "reports Claude Code as attached" "$out" "attached"
equals "adds one block to an existing file" "$(count 'slowness-check:start' "$HOME/.claude/CLAUDE.md")" "1"
contains "keeps the text that was there" "$(cat "$HOME/.claude/CLAUDE.md")" "Keep this."
contains "writes the rule text" "$(cat "$HOME/.claude/CLAUDE.md")" "Flag slow paths proactively"
check "creates the file for an installed agent" test -f "$HOME/.codex/AGENTS.md"
check_not "skips agents that are not installed" test -e "$HOME/.gemini/GEMINI.md"
equals "puts one blank line before the block" "$(sed -n '4p' "$HOME/.claude/CLAUDE.md")" ""
contains "starts the block after that blank line" "$(sed -n '5p' "$HOME/.claude/CLAUDE.md")" "slowness-check:start"

before="$(cat "$HOME/.claude/CLAUDE.md")"
out="$(bash "$ATTACH")"
contains "second run reports up to date" "$out" "up to date"
equals "second run changes nothing" "$(cat "$HOME/.claude/CLAUDE.md")" "$before"
check "--check passes when attached" bash "$ATTACH" --check

rule_copy="$WORK/rule.md"
printf '## Flag slow paths\n\nA newer rule.\n' > "$rule_copy"
check_not "--check fails when the block is out of date" env SLOWNESS_CHECK_RULE_FILE="$rule_copy" bash "$ATTACH" --check
printf '\nText after the block.\n' >> "$HOME/.claude/CLAUDE.md"
out="$(SLOWNESS_CHECK_RULE_FILE="$rule_copy" bash "$ATTACH")"
contains "reports an update" "$out" "updated"
contains "update writes the new rule" "$(cat "$HOME/.claude/CLAUDE.md")" "A newer rule."
equals "update keeps a single block" "$(count 'slowness-check:start' "$HOME/.claude/CLAUDE.md")" "1"
equals "update drops the old rule" "$(count 'Flag slow paths proactively' "$HOME/.claude/CLAUDE.md")" "0"
contains "update keeps text after the block" "$(cat "$HOME/.claude/CLAUDE.md")" "Text after the block."

before="$(cat "$HOME/.claude/CLAUDE.md")"
out="$(bash "$ATTACH" --remove --dry-run)"
contains "dry run says what it would do" "$out" "would be removed"
equals "dry run writes nothing" "$(cat "$HOME/.claude/CLAUDE.md")" "$before"

bash "$ATTACH" --remove >/dev/null
equals "remove takes the block out" "$(count 'slowness-check' "$HOME/.claude/CLAUDE.md")" "0"
equals "remove restores the file" "$(cat "$HOME/.claude/CLAUDE.md")" "$(printf '# Mine\n\nKeep this.\n\nText after the block.')"
check_not "--check fails when not attached" bash "$ATTACH" --check

new_home
mkdir -p "$HOME/.claude" "$HOME/.config/opencode" "$HOME/dotfiles"
printf '# Shared\n' > "$HOME/dotfiles/CLAUDE.md"
ln -s "$HOME/dotfiles/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
ln -s "$HOME/.claude/CLAUDE.md" "$HOME/.config/opencode/AGENTS.md"
out="$(bash "$ATTACH")"
check "keeps the symlink" test -L "$HOME/.claude/CLAUDE.md"
equals "writes through the symlink" "$(count 'slowness-check:start' "$HOME/dotfiles/CLAUDE.md")" "1"
contains "attaches once when two agents share a file" "$out" "same file"

new_home
mkdir -p "$HOME/.claude"
printf '# Mine\n\n<!-- slowness-check:start -->\nHalf a block.\n' > "$HOME/.claude/CLAUDE.md"
before="$(cat "$HOME/.claude/CLAUDE.md")"
check_not "refuses a block with no end marker" bash "$ATTACH"
equals "leaves a broken file alone" "$(cat "$HOME/.claude/CLAUDE.md")" "$before"
check_not "refuses to remove a broken block" bash "$ATTACH" --remove
equals "still leaves the broken file alone" "$(cat "$HOME/.claude/CLAUDE.md")" "$before"

new_home
check_not "fails when no agent is installed" bash "$ATTACH"
bash "$ATTACH" --file "$HOME/rules/RULES.md" >/dev/null
check "--file creates the file and its directory" grep -qF 'slowness-check:start' "$HOME/rules/RULES.md"
bash "$ATTACH" --agent gemini >/dev/null
check "--agent attaches even when the agent is not installed yet" grep -qF 'slowness-check:start' "$HOME/.gemini/GEMINI.md"
check_not "--agent rejects unknown names" bash "$ATTACH" --agent nope
check_not "rejects unknown options" bash "$ATTACH" --nope
check "--list works" bash "$ATTACH" --list
check "--help works" bash "$ATTACH" --help

new_home
mkdir -p "$HOME/.gemini/antigravity" "$HOME/.roo" "$HOME/.factory" "$HOME/.pi/agent" "$HOME/.config/goose" "$HOME/.config/kilo" "$HOME/.kiro" "$HOME/.openclaw/workspace" "$HOME/.cline"
out="$(bash "$ATTACH")"
contains "shares GEMINI.md between Gemini CLI and Antigravity" "$out" "shared with Gemini CLI"
equals "writes GEMINI.md once for Gemini CLI and Antigravity" "$(count 'slowness-check:start' "$HOME/.gemini/GEMINI.md")" "1"
check "attaches to Roo Code" grep -qF 'slowness-check:start' "$HOME/.roo/rules/slowness-check.md"
check "attaches to Factory Droid" grep -qF 'slowness-check:start' "$HOME/.factory/AGENTS.md"
check "attaches to Pi" grep -qF 'slowness-check:start' "$HOME/.pi/agent/AGENTS.md"
check "attaches to Goose" grep -qF 'slowness-check:start' "$HOME/.config/goose/.goosehints"
check "attaches to Kilo Code" grep -qF 'slowness-check:start' "$HOME/.config/kilo/AGENTS.md"
check "attaches to Kiro" grep -qF 'slowness-check:start' "$HOME/.kiro/steering/slowness-check.md"
check "attaches to OpenClaw" grep -qF 'slowness-check:start' "$HOME/.openclaw/workspace/AGENTS.md"
check "attaches to Cline fallback directory" grep -qF 'slowness-check:start' "$HOME/.cline/rules/slowness-check.md"
bash "$ATTACH" --remove >/dev/null
check_not "removes empty dedicated Roo rule file" test -e "$HOME/.roo/rules/slowness-check.md"
check_not "removes empty dedicated Kiro rule file" test -e "$HOME/.kiro/steering/slowness-check.md"
check_not "removes empty dedicated Cline rule file" test -e "$HOME/.cline/rules/slowness-check.md"

new_home
mkdir -p "$HOME/Documents/Cline"
bash "$ATTACH" >/dev/null
check "prefers ~/Documents/Cline/Rules when present" grep -qF 'slowness-check:start' "$HOME/Documents/Cline/Rules/slowness-check.md"
printf '\n# Keep this note\n' >> "$HOME/Documents/Cline/Rules/slowness-check.md"
bash "$ATTACH" --remove >/dev/null
check "keeps dedicated rule file when user text remains" grep -qF 'Keep this note' "$HOME/Documents/Cline/Rules/slowness-check.md"

new_home
GEMINI_CLI_HOME="$HOME/custom-gemini" COPILOT_HOME="$HOME/custom-copilot" \
    OPENCODE_CONFIG_DIR="$HOME/custom-opencode" PI_CODING_AGENT_DIR="$HOME/custom-pi" \
    KIRO_HOME="$HOME/custom-kiro" \
    bash "$ATTACH" --agent gemini,copilot,opencode,pi,kiro >/dev/null
check "honours GEMINI_CLI_HOME" grep -qF 'slowness-check:start' "$HOME/custom-gemini/.gemini/GEMINI.md"
check "honours COPILOT_HOME" grep -qF 'slowness-check:start' "$HOME/custom-copilot/copilot-instructions.md"
check "honours OPENCODE_CONFIG_DIR" grep -qF 'slowness-check:start' "$HOME/custom-opencode/AGENTS.md"
check "honours PI_CODING_AGENT_DIR" grep -qF 'slowness-check:start' "$HOME/custom-pi/AGENTS.md"
check "honours KIRO_HOME" grep -qF 'slowness-check:start' "$HOME/custom-kiro/steering/slowness-check.md"

echo "slow-tool-hook.sh"

payload() {
    printf '{"session_id":"s","hook_event_name":"%s","tool_name":"%s","tool_input":{"command":"%s"},"tool_response":{"stdout":"","stderr":""},"tool_use_id":"t","duration_ms":%s}' "$1" "$2" "$3" "$4"
}

# A PATH that holds the tools the hook needs, but not jq.
NO_JQ="$WORK/no-jq"
mkdir -p "$NO_JQ"
for tool in sh cat grep sed head tail printf; do
    found="$(command -v "$tool" 2>/dev/null)"
    [ -n "$found" ] && [ -x "$found" ] && ln -sf "$found" "$NO_JQ/$tool"
done

run_hook() {
    if [ "$1" = jq ]; then
        sh "$HOOK"
    else
        PATH="$NO_JQ" sh "$HOOK"
    fi
}

modes="grep"
command -v jq >/dev/null 2>&1 && modes="jq grep"

for mode in $modes; do
    out="$(payload PostToolUse Bash 'ls' 800 | run_hook "$mode")"
    equals "[$mode] silent below the threshold" "$out" ""

    out="$(payload PostToolUse Bash 'pnpm test' 47250 | run_hook "$mode")"
    contains "[$mode] reports the duration" "$out" "this Bash call took 47.2s"
    contains "[$mode] names the event" "$out" '"hookEventName":"PostToolUse"'

    out="$(payload PostToolUseFailure Bash 'make' 12000 | run_hook "$mode")"
    contains "[$mode] handles a failed call" "$out" '"hookEventName":"PostToolUseFailure"'

    out="$(payload PostToolUse Bash 'ls' 1500 | SLOWNESS_CHECK_THRESHOLD_MS=1000 run_hook "$mode")"
    contains "[$mode] honours the threshold variable" "$out" "took 1.5s"

    out="$(payload PostToolUse Bash 'ls' 20000 | SLOWNESS_CHECK_THRESHOLD_MS=abc run_hook "$mode")"
    contains "[$mode] ignores a bad threshold" "$out" "took 20.0s"

    out="$(printf '{"hook_event_name":"PostToolUse","tool_name":"Bash"}' | run_hook "$mode")"
    equals "[$mode] silent without a duration" "$out" ""

    out="$(payload PostToolUse Bash 'echo \"duration_ms\": 99999' 300 | run_hook "$mode")"
    equals "[$mode] not fooled by a duration inside the command" "$out" ""

    out="$(printf 'not json' | run_hook "$mode")"
    equals "[$mode] silent on input that is not JSON" "$out" ""
done

if command -v jq >/dev/null 2>&1; then
    out="$(payload PostToolUse Bash 'pnpm test' 47250 | sh "$HOOK")"
    check "output is valid JSON" jq -e '.hookSpecificOutput.additionalContext' <<< "$out"
fi

echo "session-rule.sh"

new_home
contains "prints the rule when it is not attached" "$(sh "$SESSION")" "Flag slow paths proactively"
mkdir -p "$HOME/.claude"
bash "$ATTACH" --agent claude >/dev/null
equals "prints nothing once the rule is attached" "$(sh "$SESSION")" ""

echo "install.sh"

new_home
mkdir -p "$HOME/.claude"
out="$(bash "$INSTALL" --dry-run)"
contains "dry run reports what would change" "$out" "would be attached"
check_not "dry run writes nothing" test -e "$HOME/.claude/CLAUDE.md"
bash "$INSTALL" --no-skills >/dev/null
check "--no-skills attaches the rule" grep -qF 'slowness-check:start' "$HOME/.claude/CLAUDE.md"
check "--check passes once attached" bash "$INSTALL" --check
bash "$INSTALL" --remove >/dev/null
equals "--remove takes the rule out" "$(count 'slowness-check' "$HOME/.claude/CLAUDE.md")" "0"
check_not "--check fails once removed" bash "$INSTALL" --check
check_not "rejects unknown options" bash "$INSTALL" --nope
check "--help works" bash "$INSTALL" --help
contains "--help works when piped on stdin" "$(bash -s -- --help < "$INSTALL")" "One-step install"
contains "--list forwards to attach.sh" "$(bash "$INSTALL" --list)" "antigravity"
bash "$INSTALL" --no-skills --agent=codex >/dev/null
check "--agent=value forwards to attach.sh" grep -qF 'slowness-check:start' "$HOME/.codex/AGENTS.md"

echo "skill files"

for skill in "$ROOT"/skills/*/; do
    name="$(basename "$skill")"
    file="$skill/SKILL.md"
    check "$name has a SKILL.md" test -f "$file"
    equals "$name frontmatter starts on line 1" "$(sed -n '1p' "$file")" "---"
    equals "$name name matches its directory" "$(sed -n 's/^name: *//p' "$file" | head -n 1)" "$name"
    description="$(sed -n 's/^description: *//p' "$file" | head -n 1)"
    check "$name has a description" test -n "$description"
    check "$name description fits in 1024 characters" test "${#description}" -le 1024
    check "$name SKILL.md stays under 500 lines" test "$(wc -l < "$file")" -lt 500
    # A skill is guidance only. Anything that changes an agent's standing
    # configuration belongs in always-on/, where the user runs it by choice.
    equals "$name ships no scripts" "$(find "$skill" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.js' \) | wc -l | tr -d ' ')" "0"
    check_not "$name does not tell the agent to edit agent config" \
        grep -rIlE 'attach\.sh|install\.sh|CLAUDE\.md|AGENTS\.md|GEMINI\.md|instruction file|always-on|every session' "$skill"
done

check_not "no em dashes in the repository" grep -rIl --exclude-dir=.git "$(printf '\342\200\224')" "$ROOT"

echo "docs and manifest"

while IFS= read -r id; do
    check "README documents agent '$id'" grep -qF "| \`$id\` |" "$ROOT/README.md"
done < <(bash "$ATTACH" --list | awk '{print $1}')

if command -v jq >/dev/null 2>&1; then
    check "marketplace.json is valid JSON" jq empty "$ROOT/.claude-plugin/marketplace.json"
fi

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
