#!/usr/bin/env bash
#
# Attach the slowness-check rule to global agent instruction files.
#
# The rule text lives in rule.md, next to this script. It is written between
# two marker comments, so it can be updated or removed later without touching
# the rest of the file. It is safe to run any number of times.
#
#   attach.sh                    attach to every agent found on this machine
#   attach.sh --check            show where the rule is attached
#   attach.sh --dry-run          show what would change, write nothing
#   attach.sh --remove           remove the rule
#   attach.sh --agent claude,codex
#   attach.sh --file ~/path/to/RULES.md
#   attach.sh --list             show the supported agents and their files

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULE_FILE="${SLOWNESS_CHECK_RULE_FILE:-$SCRIPT_DIR/rule.md}"

START_MARK="<!-- slowness-check:start"
START_LINE="<!-- slowness-check:start (managed block, change it with attach.sh from uwenayoallain/skills) -->"
END_LINE="<!-- slowness-check:end -->"

MODE="attach"
DRY_RUN=false
ONLY_AGENTS=""
EXTRA_FILES=()
SEEN=()
SAME_AS=""
PROBLEMS=0
TARGETS=0

usage() {
    sed -n '3,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

die() {
    echo "attach.sh: $*" >&2
    exit 2
}

# id|label|directory that shows the agent is installed|global instruction file
agent_table() {
    local claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    local codex_dir="${CODEX_HOME:-$HOME/.codex}"
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
    printf '%s\n' \
        "claude|Claude Code|$claude_dir|$claude_dir/CLAUDE.md" \
        "codex|Codex|$codex_dir|$codex_dir/AGENTS.md" \
        "gemini|Gemini CLI|$HOME/.gemini|$HOME/.gemini/GEMINI.md" \
        "opencode|OpenCode|$config_dir/opencode|$config_dir/opencode/AGENTS.md" \
        "copilot|GitHub Copilot CLI|$HOME/.copilot|$HOME/.copilot/copilot-instructions.md" \
        "amp|Amp|$config_dir/amp|$config_dir/amp/AGENTS.md" \
        "windsurf|Windsurf|$HOME/.codeium/windsurf|$HOME/.codeium/windsurf/memories/global_rules.md" \
        "qwen|Qwen Code|$HOME/.qwen|$HOME/.qwen/QWEN.md"
}

display_path() {
    case "$1" in
        "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
        *) printf '%s' "$1" ;;
    esac
}

report() {
    printf '  %-20s %-22s %s\n' "$1" "$2" "$3"
}

# Prints none, ok, or broken for the managed block in a file.
block_state() {
    if [ ! -f "$1" ]; then
        echo none
        return 0
    fi
    awk -v start="$START_MARK" -v end="$END_LINE" '
        index($0, start) == 1 { starts++; if (open) bad = 1; open = 1; next }
        index($0, end) == 1 { if (!open) bad = 1; open = 0; next }
        END {
            if (starts == 0 && !bad) print "none"
            else if (bad || open || starts != 1) print "broken"
            else print "ok"
        }' "$1"
}

# Prints the file with the managed block replaced in place, or appended.
with_block() {
    local file="$1" state="$2"
    if [ "$state" = ok ]; then
        awk -v start="$START_MARK" -v end="$END_LINE" -v block="$BLOCK_FILE" '
            skipping { if (index($0, end) == 1) skipping = 0; next }
            index($0, start) == 1 {
                while ((getline line < block) > 0) print line
                close(block)
                skipping = 1
                next
            }
            { print }' "$file"
        return 0
    fi
    if [ -f "$file" ]; then
        awk '{ lines[NR] = $0 }
            END {
                n = NR
                while (n > 0 && lines[n] ~ /^[ \t\r]*$/) n--
                for (i = 1; i <= n; i++) print lines[i]
                if (n > 0) print ""
            }' "$file"
    fi
    cat "$BLOCK_FILE"
}

# Prints the file without the managed block and the blank line before it.
without_block() {
    awk -v start="$START_MARK" -v end="$END_LINE" '
        function flush(  i) { for (i = 0; i < held; i++) print blank[i]; held = 0 }
        skipping { if (index($0, end) == 1) skipping = 0; next }
        index($0, start) == 1 { if (held > 0) held--; flush(); skipping = 1; next }
        /^[ \t\r]*$/ { blank[held++] = $0; next }
        { flush(); print }
        END { flush() }' "$1"
}

# Redirecting into the path keeps symlinks and file modes as they are.
write_through() {
    local source="$1" file="$2"
    [ -e "$file" ] || mkdir -p "$(dirname "$file")"
    cat "$source" > "$file"
}

already_seen() {
    local file="$1" other
    SAME_AS=""
    for other in "${SEEN[@]}"; do
        if [ "$file" = "$other" ] || { [ -e "$file" ] && [ "$file" -ef "$other" ]; }; then
            SAME_AS="$other"
            return 0
        fi
    done
    return 1
}

handle_target() {
    local label="$1" file="$2" shown state
    shown="$(display_path "$file")"
    TARGETS=$((TARGETS + 1))

    if already_seen "$file"; then
        report "$label" "same file" "$shown is $(display_path "$SAME_AS")"
        return 0
    fi
    SEEN+=("$file")

    state="$(block_state "$file")"
    if [ "$state" = broken ]; then
        report "$label" "markers are broken" "$shown (fix the slowness-check markers by hand)"
        PROBLEMS=$((PROBLEMS + 1))
        return 0
    fi

    case "$MODE" in
        check)
            if [ "$state" = none ]; then
                report "$label" "not attached" "$shown"
                PROBLEMS=$((PROBLEMS + 1))
                return 0
            fi
            with_block "$file" "$state" > "$TMP_OUT"
            if cmp -s "$TMP_OUT" "$file"; then
                report "$label" "attached" "$shown"
            else
                report "$label" "attached, out of date" "$shown"
                PROBLEMS=$((PROBLEMS + 1))
            fi
            ;;
        attach)
            with_block "$file" "$state" > "$TMP_OUT"
            if [ -f "$file" ] && cmp -s "$TMP_OUT" "$file"; then
                report "$label" "up to date" "$shown"
                return 0
            fi
            local verb="attached"
            [ "$state" = ok ] && verb="updated"
            if [ "$DRY_RUN" = true ]; then
                report "$label" "would be $verb" "$shown"
            else
                write_through "$TMP_OUT" "$file"
                report "$label" "$verb" "$shown"
            fi
            ;;
        remove)
            if [ "$state" = none ]; then
                report "$label" "not attached" "$shown"
                return 0
            fi
            if [ "$DRY_RUN" = true ]; then
                report "$label" "would be removed" "$shown"
            else
                without_block "$file" > "$TMP_OUT"
                write_through "$TMP_OUT" "$file"
                report "$label" "removed" "$shown"
            fi
            ;;
    esac
    return 0
}

agent_selected() {
    case ",$ONLY_AGENTS," in
        *",$1,"*) return 0 ;;
    esac
    return 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --check) MODE="check" ;;
        --remove | --detach) MODE="remove" ;;
        --dry-run | -n) DRY_RUN=true ;;
        --agent | -a)
            [ $# -ge 2 ] || die "$1 needs a value"
            ONLY_AGENTS="$ONLY_AGENTS,$2"
            shift
            ;;
        --agent=*) ONLY_AGENTS="$ONLY_AGENTS,${1#*=}" ;;
        --file | -f)
            [ $# -ge 2 ] || die "$1 needs a value"
            EXTRA_FILES+=("$2")
            shift
            ;;
        --file=*) EXTRA_FILES+=("${1#*=}") ;;
        --list)
            agent_table | while IFS='|' read -r id label _ file; do
                printf '  %-10s %-20s %s\n' "$id" "$label" "$(display_path "$file")"
            done
            exit 0
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *) die "unknown option '$1' (try --help)" ;;
    esac
    shift
done

[ -f "$RULE_FILE" ] || die "rule file not found: $RULE_FILE"

ONLY_AGENTS="${ONLY_AGENTS#,}"
if [ -n "$ONLY_AGENTS" ]; then
    known=",$(agent_table | cut -d'|' -f1 | tr '\n' ',')"
    for name in $(printf '%s' "$ONLY_AGENTS" | tr ',' ' '); do
        case "$known" in
            *",$name,"*) ;;
            *) die "unknown agent '$name' (see --list)" ;;
        esac
    done
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
BLOCK_FILE="$TMP_DIR/block"
TMP_OUT="$TMP_DIR/out"
{
    printf '%s\n\n' "$START_LINE"
    cat "$RULE_FILE"
    printf '\n%s\n' "$END_LINE"
} > "$BLOCK_FILE"

case "$MODE" in
    check) echo "slowness-check rule:" ;;
    remove) echo "Removing the slowness-check rule:" ;;
    *) echo "Attaching the slowness-check rule:" ;;
esac

# Named agents are always handled. Without --agent, every installed agent is,
# unless --file narrowed the run to specific files.
if [ -n "$ONLY_AGENTS" ] || [ ${#EXTRA_FILES[@]} -eq 0 ]; then
    while IFS='|' read -r id label dir file; do
        if [ -n "$ONLY_AGENTS" ]; then
            agent_selected "$id" || continue
        elif [ ! -d "$dir" ]; then
            continue
        fi
        handle_target "$label" "$file"
    done < <(agent_table)
fi

for file in "${EXTRA_FILES[@]}"; do
    handle_target "file" "$file"
done

if [ "$TARGETS" -eq 0 ]; then
    echo "  No supported agent found. Name a file with --file <path>, or see --list." >&2
    exit 1
fi

[ "$PROBLEMS" -eq 0 ] || exit 1
exit 0
