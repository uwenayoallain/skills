#!/usr/bin/env bash
#
# One-step install for https://github.com/uwenayoallain/skills
#
#   curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash
#
# 1. Installs the skills for the agents on this machine (npx skills add -g).
# 2. Attaches the always-on rules to each agent's global instruction file.
#
# Options:
#   --no-skills      skip step 1, only attach the rules
#   --no-attach      skip step 2, only install the skills
#   --dry-run        show what step 2 would change, write nothing
#   --agent <ids>    limit step 2 to these agents, for example claude,codex

set -eo pipefail

REPO="uwenayoallain/skills"
RAW="https://raw.githubusercontent.com/$REPO/main"
SKILL="slowness-check"

INSTALL_SKILLS=true
ATTACH=true
ATTACH_ARGS=()

while [ $# -gt 0 ]; do
    case "$1" in
        --no-skills) INSTALL_SKILLS=false ;;
        --no-attach) ATTACH=false ;;
        --dry-run)
            INSTALL_SKILLS=false
            ATTACH_ARGS+=("--dry-run")
            ;;
        --agent)
            [ $# -ge 2 ] || { echo "install.sh: --agent needs a value" >&2; exit 2; }
            ATTACH_ARGS+=("--agent" "$2")
            shift
            ;;
        -h | --help)
            sed -n '3,14p' "${BASH_SOURCE[0]:-$0}" 2>/dev/null | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "install.sh: unknown option '$1'" >&2
            exit 2
            ;;
    esac
    shift
done

step() {
    printf '\n==> %s\n' "$1"
}

if [ "$INSTALL_SKILLS" = true ]; then
    step "Installing skills from $REPO"
    if command -v npx >/dev/null 2>&1; then
        npx --yes skills add "$REPO" --global --yes </dev/null \
            || echo "Could not install the skills with the skills CLI, continuing"
    else
        echo "npx not found, so the skills were not installed."
        echo "Install Node.js, then run: npx skills add $REPO -g"
    fi
fi

[ "$ATTACH" = true ] || exit 0

step "Attaching the always-on rule"

attach=""
for candidate in \
    "$(dirname "${BASH_SOURCE[0]:-.}")/skills/$SKILL/scripts/attach.sh" \
    "$HOME/.agents/skills/$SKILL/scripts/attach.sh" \
    "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills/$SKILL/scripts/attach.sh"; do
    if [ -f "$candidate" ] && [ -f "$(dirname "$candidate")/../rule.md" ]; then
        attach="$candidate"
        break
    fi
done

# No installed copy: fetch the two files the script needs.
if [ -z "$attach" ]; then
    command -v curl >/dev/null 2>&1 || { echo "install.sh: curl is required" >&2; exit 1; }
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p "$tmp/scripts"
    curl -fsSL "$RAW/skills/$SKILL/rule.md" -o "$tmp/rule.md"
    curl -fsSL "$RAW/skills/$SKILL/scripts/attach.sh" -o "$tmp/scripts/attach.sh"
    attach="$tmp/scripts/attach.sh"
fi

bash "$attach" "${ATTACH_ARGS[@]}"

printf '\nDone. Undo with: bash %s --remove\n' "$attach"
