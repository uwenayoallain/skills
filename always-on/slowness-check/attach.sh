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
SEEN_LABELS=()
SAME_AS=""
SAME_LABEL=""
PROBLEMS=0
TARGETS=0

usage() {
    cat <<'EOF'
Attach the slowness-check rule to global agent instruction files.

The rule text lives in rule.md, next to this script. It is written between
two marker comments, so it can be updated or removed later without touching
the rest of the file. It is safe to run any number of times.

  attach.sh                    attach to every agent found on this machine
  attach.sh --check            show where the rule is attached
  attach.sh --dry-run          show what would change, write nothing
  attach.sh --remove           remove the rule
  attach.sh --agent claude,codex
  attach.sh --file ~/path/to/RULES.md
  attach.sh --list             show the supported agents and their files
EOF
}

die() {
    echo "attach.sh: $*" >&2
    exit 2
}

# id|label|directory that shows the agent is installed|global instruction file
agent_table() {
    local claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    local codex_dir="${CODEX_HOME:-$HOME/.codex}"
    local gemini_dir="${GEMINI_CLI_HOME:-$HOME}/.gemini"
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
    local opencode_dir="${OPENCODE_CONFIG_DIR:-$config_dir/opencode}"
    local copilot_dir="${COPILOT_HOME:-$HOME/.copilot}"
    local pi_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
    local kiro_dir="${KIRO_HOME:-$HOME/.kiro}"
    local cline_dir="$HOME/Documents/Cline"
    local cline_file="$HOME/Documents/Cline/Rules/slowness-check.md"
    if [ ! -d "$cline_dir" ] && [ -d "$HOME/.cline" ]; then
        cline_dir="$HOME/.cline"
        cline_file="$HOME/.cline/rules/slowness-check.md"
    fi
    local agy_dir="$HOME/.gemini/antigravity"
    if [ ! -d "$agy_dir" ] && [ -d "$HOME/.gemini/config" ]; then
        agy_dir="$HOME/.gemini/config"
    fi
    printf '%s\n' \
        "claude|Claude Code|$claude_dir|$claude_dir/CLAUDE.md" \
        "codex|Codex|$codex_dir|$codex_dir/AGENTS.md" \
        "gemini|Gemini CLI|$gemini_dir|$gemini_dir/GEMINI.md" \
        "antigravity|Antigravity|$agy_dir|$HOME/.gemini/GEMINI.md" \
        "opencode|OpenCode|$opencode_dir|$opencode_dir/AGENTS.md" \
        "copilot|GitHub Copilot CLI|$copilot_dir|$copilot_dir/copilot-instructions.md" \
        "amp|Amp|$config_dir/amp|$config_dir/amp/AGENTS.md" \
        "windsurf|Windsurf|$HOME/.codeium/windsurf|$HOME/.codeium/windsurf/memories/global_rules.md" \
        "cline|Cline|$cline_dir|$cline_file" \
        "roo|Roo Code|$HOME/.roo|$HOME/.roo/rules/slowness-check.md" \
        "kilo|Kilo Code|$config_dir/kilo|$config_dir/kilo/AGENTS.md" \
        "kiro|Kiro|$kiro_dir|$kiro_dir/steering/slowness-check.md" \
        "droid|Factory Droid|$HOME/.factory|$HOME/.factory/AGENTS.md" \
        "goose|Goose|$config_dir/goose|$config_dir/goose/.goosehints" \
        "pi|Pi|$pi_dir|$pi_dir/AGENTS.md" \
        "openclaw|OpenClaw|$HOME/.openclaw/workspace|$HOME/.openclaw/workspace/AGENTS.md" \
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
    local file="$1" i=0 other
    SAME_AS=""
    SAME_LABEL=""
    while [ "$i" -lt "${#SEEN[@]}" ]; do
        other="${SEEN[$i]}"
        if [ "$file" = "$other" ] || { [ -e "$file" ] && [ "$file" -ef "$other" ]; }; then
            SAME_AS="$other"
            SAME_LABEL="${SEEN_LABELS[$i]}"
            return 0
        fi
        i=$((i + 1))
    done
    return 1
}

handle_target() {
    local label="$1" file="$2" shown state same_shown
    shown="$(display_path "$file")"
    TARGETS=$((TARGETS + 1))

    if already_seen "$file"; then
        same_shown="$(display_path "$SAME_AS")"
        if [ "$shown" = "$same_shown" ]; then
            report "$label" "same file" "$shown (shared with $SAME_LABEL)"
        else
            report "$label" "same file" "$shown is $same_shown"
        fi
        return 0
    fi
    SEEN+=("$file")
    SEEN_LABELS+=("$label")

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
                if [ ! -s "$TMP_OUT" ] && [ ! -L "$file" ] && [ "$(basename "$file")" = "slowness-check.md" ]; then
                    rm -f "$file"
                else
                    write_through "$TMP_OUT" "$file"
                fi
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
                printf '  %-13s %-20s %s\n' "$id" "$label" "$(display_path "$file")"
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
