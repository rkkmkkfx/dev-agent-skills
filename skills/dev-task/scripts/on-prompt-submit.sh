#!/usr/bin/env bash
# UserPromptSubmit backstop for the [subproject] [type?] convention.
#
# Claude Code and hook-capable Codex hosts skip skills unless the model
# chooses to load them. This script is the mechanical reminder: when the
# submitted prompt uses leading [] tags, emit additionalContext that
# points at this skill. It does not rewrite the prompt, does not block,
# and never writes the prompt to disk (the body may contain secrets).
#
# Input: host JSON on stdin ({"prompt":"..."} or {"user_prompt":"..."}),
#        or --prompt TEXT for tests.
# Output: hookSpecificOutput JSON on stdout, or nothing. Always exit 0.
set -uo pipefail
# Never crash the host session: parse failures and unbound vars still exit 0.
trap 'exit 0' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SKILL_MD="$SKILL_DIR/SKILL.md"
AGENTS_MD="$SKILL_DIR/AGENTS.md"

PROMPT=""
HAVE_PROMPT=0

usage() {
  echo "usage: on-prompt-submit.sh [--prompt TEXT]  # or JSON on stdin" >&2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --prompt)
      if [ "$#" -lt 2 ]; then exit 0; fi
      PROMPT="$2"
      HAVE_PROMPT=1
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      # Unknown flag: ignore so a host adding args cannot break the hook.
      shift
      ;;
  esac
done

json_get_prompt() {
  python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)
for key in ("prompt", "user_prompt", "text"):
    val = data.get(key)
    if isinstance(val, str) and val:
        sys.stdout.write(val)
        break
' 2>/dev/null
}

if [ "$HAVE_PROMPT" -eq 0 ]; then
  raw="$(cat || true)"
  case "$raw" in
    '{'*)
      if command -v python3 >/dev/null 2>&1; then
        PROMPT="$(printf '%s' "$raw" | json_get_prompt || true)"
      fi
      ;;
    '')
      PROMPT=""
      ;;
    *)
      # Plain-text stdin (tests / hosts that do not wrap JSON).
      PROMPT="$raw"
      ;;
  esac
fi

# Identifier tag: starts with a letter, 2–64 chars, no markdown-link `(`.
# Excludes [x]/[ ] checkboxes, [1] footnotes, [12:15:file] citations.
is_ident_tag() {
  [[ "$1" =~ ^[A-Za-z][A-Za-z0-9._/-]{1,63}$ ]]
}

# First line whose remaining text (after optional /slash-commands) begins
# with one or more identifier [] tags followed by a non-tag token.
find_tagged_line() {
  local line stripped body rest tags
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    stripped="${line#"${line%%[![:space:]]*}"}"
    [ -n "$stripped" ] || continue
    while [[ "$stripped" =~ ^/([A-Za-z][A-Za-z0-9._/-]*)[[:space:]]+(.*)$ ]]; do
      stripped="${BASH_REMATCH[2]}"
      stripped="${stripped#"${stripped%%[![:space:]]*}"}"
    done
    tags=""
    rest="$stripped"
    while [[ "$rest" == \[* ]]; do
      body="${rest#\[}"
      case "$body" in
        *']'*) body="${body%%]*}" ;;
        *) break ;;
      esac
      rest="${rest#\[$body\]}"
      case "$rest" in
        '('*) tags=""; break ;;
      esac
      if ! is_ident_tag "$body"; then
        tags=""
        break
      fi
      tags="${tags}[${body}] "
      rest="${rest#"${rest%%[![:space:]]*}"}"
    done
    rest="${rest#"${rest%%[![:space:]]*}"}"
    if [ -n "$tags" ] && [ -n "$rest" ]; then
      printf '%s' "${tags% }"
      return 0
    fi
  done
  return 1
}

TAGS="$(printf '%s\n' "$PROMPT" | find_tagged_line || true)"
[ -n "$TAGS" ] || exit 0

context="$(printf '%s\n' \
  "Tagged task detected: $TAGS" \
  "" \
  "This prompt uses the [subproject] [type?] convention. Load and follow the dev-task skill before any other work. Your first tool calls must read:" \
  "  $SKILL_MD" \
  "  $AGENTS_MD" \
  "" \
  "Pipeline: Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown" \
  "Do not skip phases. Do not start coding before Spec and Plan exist." \
  "Do not rewrite the raw request. This hook does not change the user's prompt.")"

emit_json() {
  if command -v python3 >/dev/null 2>&1; then
    if printf '%s' "$1" | python3 -c '
import json, sys
print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit",
        "additionalContext": sys.stdin.read(),
    }
}, ensure_ascii=False))
'; then
      return 0
    fi
  fi
  # Flattened fallback when python3 is missing (hosts normally have it).
  local flat esc
  flat="$(printf '%s' "$1" | tr '\n' ' ')"
  esc="$(printf '%s' "$flat" | sed 's/\\/\\\\/g; s/"/\\"/g')"
  printf '%s\n' "{\"hookSpecificOutput\":{\"hookEventName\":\"UserPromptSubmit\",\"additionalContext\":\"$esc\"}}"
}

if ! emit_json "$context"; then
  exit 0
fi
echo "dev-task: tagged prompt $TAGS — injected skill reminder" >&2
exit 0
