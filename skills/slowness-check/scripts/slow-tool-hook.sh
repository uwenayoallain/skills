#!/bin/sh
#
# PostToolUse and PostToolUseFailure hook for Claude Code.
#
# Reads the hook payload on stdin. When the tool call ran at least as long as
# the threshold, it gives Claude the measured duration, so the slowness check
# reports a real number. It prints nothing for faster calls.
#
#   SLOWNESS_CHECK_THRESHOLD_MS   shortest duration to report (default 10000)

threshold="${SLOWNESS_CHECK_THRESHOLD_MS:-10000}"
case "$threshold" in
    '' | *[!0-9]*) threshold=10000 ;;
esac

input=$(cat)
case "$input" in
    *'"duration_ms"'*) ;;
    *) exit 0 ;;
esac

ms=""
event=""
tool=""

if command -v jq >/dev/null 2>&1; then
    parsed=$(printf '%s' "$input" | jq -r '[
        (.duration_ms | if type == "number" then floor else "" end),
        (.hook_event_name // "-"),
        (.tool_name // "-")
    ] | map(tostring) | join(" ")' 2>/dev/null)
    # shellcheck disable=SC2086
    set -- $parsed
    if [ $# -eq 3 ]; then
        ms=$1
        event=$2
        tool=$3
    fi
fi

# Without jq, or when it could not parse the payload, read the three plain
# fields with grep. Quotes inside JSON strings are escaped, so these patterns
# only match real keys. The top-level duration is the last one in the payload.
if [ -z "$ms" ]; then
    ms=$(printf '%s' "$input" | grep -o '"duration_ms" *: *[0-9][0-9]*' | tail -n 1 | grep -o '[0-9][0-9]*$')
    event=$(printf '%s' "$input" | grep -o '"hook_event_name" *: *"[A-Za-z]*"' | head -n 1 | sed 's/.*"\([A-Za-z]*\)"$/\1/')
    tool=$(printf '%s' "$input" | grep -o '"tool_name" *: *"[A-Za-z0-9_.-]*"' | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/')
fi

case "$ms" in
    '' | *[!0-9]*) exit 0 ;;
esac
[ "$ms" -ge "$threshold" ] || exit 0

case "$event" in
    PostToolUse | PostToolUseFailure) ;;
    *) event="PostToolUse" ;;
esac
case "$tool" in
    '' | - | *[!A-Za-z0-9_.-]*) tool="tool" ;;
esac

seconds="$((ms / 1000)).$((ms % 1000 / 100))s"

printf '{"hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$event" \
    "slowness-check: this $tool call took $seconds. If that is slower than the work it did should take, tell the user in your next message: the measured time, the likely cause, and a concrete fix. If the time was expected (heavy work, a first run filling a cache, a deliberate wait), do not mention it."
