#!/usr/bin/env bash
#
# Allowlist guard: fails if any file OTHER than services/DockerService.qml
# invokes a Docker command outside the constitution's exhaustive allowlist
# (Constitution §Additional Constraints, contracts/docker-service.md, Principle I).
#
# DockerService.qml is the SOLE owner of Docker access (Principle IV) and defines
# the frozen builder map (research R13). Every other file must not construct or
# assign a Docker command. This guard enforces that boundary.
#
# Usage: ./tests/allowlist-guard.sh [root]
#   root defaults to the script's parent directory (the repo root).

set -uo pipefail
ROOT="${1:-$(CDPATH="" cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"

PERMITTED_VERBS=(ps images network volume inspect events version info compose start stop)

VIOLATIONS=0
SCANNED=0

log_violation() {
    echo "VIOLATION: $1" >&2
    VIOLATIONS=$((VIOLATIONS + 1))
}

is_permitted_verb() {
    local v="$1"
    for p in "${PERMITTED_VERBS[@]}"; do
        if [[ "$v" == "$p" ]]; then return 0; fi
    done
    return 1
}

is_comment_line() {
    if printf '%s' "$1" | grep -qE '^[[:space:]]*(#|//)'; then
        return 0
    fi
    return 1
}

scan_line() {
    local file="$1"
    local line="$2"
    local lineno="$3"

    [[ "$line" == *"docker"* ]] || return

    # DockerService.qml owns the allowlist — skip it.
    [[ "$file" == */DockerService.qml ]] && return

    # Skip prose mentions that are not CLI invocations.
    [[ "$line" == *"DockerService"* ]] && return
    [[ "$line" == *"docker-service.md"* ]] && return
    [[ "$line" == *"docker card"* ]] && return
    [[ "$line" == *"docker group"* ]] && return
    [[ "$line" == *"docker CLI"* ]] && return
    [[ "$line" == *"docker daemon"* ]] && return
    [[ "$line" == *"docker socket"* ]] && return

    # Find "docker " (space-separated) followed by a verb word.
    local rest="${line#*docker }"
    if [[ "$rest" == "$line" ]]; then
        return
    fi
    # Strip trailing delimiters (space, comma, paren, period, semicolon, quote, dash).
    local verb="${rest%%[[:space:]]*}"
    verb="${verb%%,*}"
    verb="${verb%%)*}"
    verb="${verb%.}"
    verb="${verb%;*}"
    verb="${verb#\"}"
    verb="${verb#-}"
    if [[ -n "$verb" ]] && ! is_permitted_verb "$verb"; then
        log_violation "$file:$lineno: potential non-permitted docker verb '$verb' in: $line"
    fi
}

scan_file() {
    local file="$1"
    SCANNED=$((SCANNED + 1))
    local lineno=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        if is_comment_line "$line"; then continue; fi
        scan_line "$file" "$line" "$lineno"
    done < "$file"
}

FILES=()
while IFS= read -r -d '' f; do
    FILES+=("$f")
done < <(find "$ROOT" -type f \( -name '*.qml' -o -name '*.js' -o -name '*.sh' \) -not -path '*/.specify/*' -not -path '*/node_modules/*' -not -path '*/tests/*' -print0 | sort -z)

for f in "${FILES[@]}"; do
    scan_file "$f"
done

echo "Scanned $SCANNED file(s)."
if [[ $VIOLATIONS -gt 0 ]]; then
    echo "ALLOWLIST GUARD FAILED: $VIOLATIONS violation(s) found." >&2
    exit 1
fi
echo "ALLOWLIST GUARD PASSED: no Docker invocations outside the constitution allowlist."
exit 0
