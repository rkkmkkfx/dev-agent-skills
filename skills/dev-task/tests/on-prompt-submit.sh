#!/usr/bin/env bash
# Matcher + JSON-shape regressions for the UserPromptSubmit tagged-task hook.
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../scripts" && pwd)/on-prompt-submit.sh"
WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/on-prompt-submit.XXXXXX")"
CTX="$WORKDIR/ctx"
ERR="$WORKDIR/err"
trap 'rm -rf "$WORKDIR"' EXIT

fails=0
fail() { printf '  FAIL %s\n' "$*" >&2; fails=$((fails + 1)); }
ok() { printf '  ok   %s\n' "$*"; }

run_prompt() {
  bash "$SCRIPT" --prompt "$1" 2>/dev/null || true
}

run_json() {
  printf '%s' "$1" | bash "$SCRIPT" 2>/dev/null || true
}

expect_empty() {
  local label="$1" out="$2"
  if [ -n "$out" ]; then
    fail "$label: expected no output, got [$out]"
  else
    ok "$label (silent)"
  fi
}

expect_tags() {
  local label="$1" out="$2" tags="$3"
  if [ -z "$out" ]; then
    fail "$label: expected JSON, got empty"
    return
  fi
  if ! printf '%s' "$out" | python3 -c '
import json, sys
data = json.load(sys.stdin)
ctx = data["hookSpecificOutput"]["additionalContext"]
event = data["hookSpecificOutput"]["hookEventName"]
assert event == "UserPromptSubmit", event
assert "Do not rewrite the raw request." in ctx
assert "SKILL.md" in ctx
assert "AGENTS.md" in ctx
assert "Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown" in ctx
sys.stdout.write(ctx)
' >"$CTX" 2>"$ERR"; then
    fail "$label: invalid JSON ($out) $(cat "$ERR" 2>/dev/null || true)"
    return
  fi
  if grep -F -q "Tagged task detected: $tags" "$CTX"; then
    ok "$label → $tags"
  else
    fail "$label: missing tags [$tags] in $(head -1 "$CTX")"
  fi
}

# Matches — leading tags, optional type, slash-command prefix, later line.
expect_tags "two tags" "$(run_prompt '[web] [bug] Fix license download')" "[web] [bug]"
expect_tags "type omitted" "$(run_prompt '[download-service] Add progress events')" "[download-service]"
expect_tags "slash prefix" "$(run_prompt '/dev-task [web] [feature] Add bar')" "[web] [feature]"
expect_tags "later line" "$(run_prompt $'Please do this carefully.\n\n[platform] [jira] Reconcile the agenda')" "[platform] [jira]"
expect_tags "alias type" "$(run_prompt '[admin-plugin] [fix] Handle trial zip')" "[admin-plugin] [fix]"

# JSON stdin (host payload).
expect_tags "json prompt field" \
  "$(run_json '{"hook_event_name":"UserPromptSubmit","prompt":"[web] [bug] Fix foo"}')" \
  "[web] [bug]"
expect_tags "json user_prompt field" \
  "$(run_json '{"user_prompt":"[api] [docs] Document the client"}')" \
  "[api] [docs]"

# Non-matches — markdown, checkboxes, citations, untagged prose, tags with no body.
expect_empty "markdown link" "$(run_prompt 'See the [docs](https://example.com) first')"
expect_empty "checkbox" "$(run_prompt '[x] I finished the review')"
expect_empty "empty checkbox" "$(run_prompt '[ ] unchecked item')"
expect_empty "code citation" "$(run_prompt '[12:15:app/foo.ts] looks wrong')"
expect_empty "untagged" "$(run_prompt 'Fix the broken download flow')"
expect_empty "tags only" "$(run_prompt '[web] [bug]')"
expect_empty "empty" "$(run_prompt '')"
expect_empty "json without tags" "$(run_json '{"prompt":"hello world"}')"
expect_empty "mid-sentence tags" "$(run_prompt 'Please treat this as [web] [bug] Fix foo')"

# Prompt body (and secrets in it) must not appear in hook output — only tags.
secret_out="$(run_prompt '[web] [bug] Fix leak TOKEN=supersecret')"
expect_tags "secret body omitted" "$secret_out" "[web] [bug]"
if printf '%s' "$secret_out" | grep -F -q 'supersecret' || printf '%s' "$secret_out" | grep -F -q 'TOKEN='; then
  fail "prompt body leaked into hook output"
else
  ok "prompt body not echoed"
fi

# Hook never exits non-zero.
if bash "$SCRIPT" --prompt '[web] [bug] Fix foo' >/dev/null; then
  ok "tagged exit 0"
else
  fail "tagged exit $?"
fi
if bash "$SCRIPT" --prompt 'no tags here' >/dev/null; then
  ok "untagged exit 0"
else
  fail "untagged exit $?"
fi
if printf '%s' 'not-json-and-not-tagged' | bash "$SCRIPT" >/dev/null; then
  ok "plain stdin exit 0"
else
  fail "plain stdin exit $?"
fi

echo ""
if [ "$fails" -eq 0 ]; then
  printf 'on-prompt-submit regressions: PASS\n'
  exit 0
fi
printf 'on-prompt-submit regressions: %s FAIL\n' "$fails"
exit 1
