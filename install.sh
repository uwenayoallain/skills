#!/usr/bin/env bash
#
# One-step install for https://github.com/uwenayoallain/skills
#
#   curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash
#
# 1. Installs the skills for the agents on this machine (npx skills add -g).
# 2. Attaches the always-on rules to each agent's global instruction file.
#    This step is the only one that edits your agent config, and it only runs
#    because you ran this script. The skills never do it on their own.
#
# Options (pass them after `bash -s --` when piping from curl):
#   --no-skills      skip step 1, only attach the rules
#   --no-attach      skip step 2, only install the skills
#   --dry-run, -n    show what step 2 would change, write nothing
#   --check          show where the rules are attached, write nothing
#   --remove         take the rules out again, write nothing else
#   --list           show the supported agents and their files
#   --agent <ids>    limit step 2 to these agents, for example claude,codex
#   --file <path>    attach to another instruction file

set -eo pipefail

REPO="uwenayoallain/skills"
RAW="https://raw.githubusercontent.com/$REPO/main"
RULES="slowness-check"

INSTALL_SKILLS=true
ATTACH=true
LIST_ONLY=false
ATTACH_ARGS=()

usage() {
    cat <<'EOF'
One-step install for https://github.com/uwenayoallain/skills

  curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash

1. Installs the skills for the agents on this machine (npx skills add -g).
2. Attaches the always-on rules to each agent's global instruction file.
   This step is the only one that edits your agent config, and it only runs
   because you ran this script. The skills never do it on their own.

Options (pass them after `bash -s --` when piping from curl):
  --no-skills      skip step 1, only attach the rules
  --no-attach      skip step 2, only install the skills
  --dry-run, -n    show what step 2 would change, write nothing
  --check          show where the rules are attached, write nothing
  --remove         take the rules out again, write nothing else
  --list           show the supported agents and their files
  --agent <ids>    limit step 2 to these agents, for example claude,codex
  --file <path>    attach to another instruction file
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --no-skills) INSTALL_SKILLS=false ;;
        --no-attach) ATTACH=false ;;
        --dry-run | -n | --check | --remove | --detach)
            INSTALL_SKILLS=false
            ATTACH_ARGS+=("$1")
            ;;
        --list)
            INSTALL_SKILLS=false
            LIST_ONLY=true
            ATTACH_ARGS+=("$1")
            ;;
        --agent | -a | --file | -f)
            [ $# -ge 2 ] || { echo "install.sh: $1 needs a value" >&2; exit 2; }
            ATTACH_ARGS+=("$1" "$2")
            shift
            ;;
        --agent=* | --file=*)
            ATTACH_ARGS+=("$1")
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            echo "install.sh: unknown option '$1' (try --help)" >&2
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

[ "$LIST_ONLY" = true ] || step "Always-on rules"

# A clone of the repository has the files next to this script. Piped from
# curl, there is no clone, so the two files each rule needs are fetched.
here="$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd || true)"
tmp=""
trap '[ -z "$tmp" ] || rm -rf "$tmp"' EXIT

status=0
for rule in $RULES; do
    attach="$here/always-on/$rule/attach.sh"
    if [ ! -f "$attach" ] || [ ! -f "$here/always-on/$rule/rule.md" ]; then
        command -v curl >/dev/null 2>&1 || { echo "install.sh: curl is required" >&2; exit 1; }
        [ -n "$tmp" ] || tmp="$(mktemp -d)"
        mkdir -p "$tmp/$rule"
        curl -fsSL "$RAW/always-on/$rule/rule.md" -o "$tmp/$rule/rule.md"
        curl -fsSL "$RAW/always-on/$rule/attach.sh" -o "$tmp/$rule/attach.sh"
        attach="$tmp/$rule/attach.sh"
    fi
    bash "$attach" "${ATTACH_ARGS[@]}" || status=$?
done

if [ "$status" -eq 0 ] && [ "$LIST_ONLY" = false ]; then
    case " ${ATTACH_ARGS[*]} " in
        *" --remove "* | *" --detach "* | *" --check "* | *" --dry-run "* | *" -n "*) ;;
        *) printf '\nDone. Undo with:\n  curl -fsSL %s/install.sh | bash -s -- --remove\n' "$RAW" ;;
    esac
fi

exit "$status"
