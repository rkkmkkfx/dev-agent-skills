#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIB="$ROOT/skills/dev-learn/scripts/memory-lib.sh"
CAPTURE="$ROOT/skills/dev-learn/scripts/capture-correction.sh"
STATE_CAPTURE="$ROOT/skills/dev-learn/scripts/capture-state.sh"
OBSERVATION_CAPTURE="$ROOT/skills/dev-learn/scripts/capture.sh"
TMP_REPO="$(mktemp -d "${TMPDIR:-/tmp}/dev-learn-memory-test.XXXXXX")"
TMP_REPO="$(cd "$TMP_REPO" && pwd -P)"
trap 'rm -rf "$TMP_REPO"' EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  [ "$1" = "$2" ] || fail "expected [$1], got [$2]"
}

assert_file_contains() {
  grep -F -- "$2" "$1" >/dev/null || fail "expected $1 to contain [$2]"
}

assert_file_not_contains() {
  if grep -F -- "$2" "$1" >/dev/null; then
    fail "expected $1 not to contain [$2]"
  fi
}

git -C "$TMP_REPO" init -q
git -C "$TMP_REPO" config user.email test@example.invalid
git -C "$TMP_REPO" config user.name "Dev Learn Test"
touch "$TMP_REPO/README.md"
git -C "$TMP_REPO" add README.md
git -C "$TMP_REPO" commit -qm initial

# shellcheck source=/dev/null
source "$LIB"

repo_root="$(cd "$TMP_REPO" && memory_repo_root)"
assert_eq "$TMP_REPO" "$repo_root"
assert_eq "$TMP_REPO/.agent" "$(cd "$TMP_REPO" && memory_agent_dir)"
repo_id="$(cd "$TMP_REPO" && memory_repo_id)"
[ -n "$repo_id" ] || fail "repository identity was empty"
assert_eq "$repo_id" "$(cd "$TMP_REPO" && memory_repo_id)"

memory_secret_free 'Run the focused tests.' || fail 'ordinary text was rejected'
if memory_secret_free 'token=super-secret-value'; then
  fail 'token payload was accepted'
fi
if memory_secret_free '-----BEGIN PRIVATE KEY-----'; then
  fail 'private key payload was accepted'
fi

escaped="$(memory_json_escape 'quote" slash\ line
next')"
assert_eq 'quote\" slash\\ line\nnext' "$escaped"

mkdir -p "$TMP_REPO/.agent"
printf 'old\n' > "$TMP_REPO/.agent/state.md"
printf 'new\n' | (cd "$TMP_REPO" && memory_atomic_replace '.agent/state.md')
assert_eq 'new' "$(cat "$TMP_REPO/.agent/state.md")"

(cd "$TMP_REPO" && bash "$CAPTURE" \
  --kind explicit_correction \
  --summary 'Run tests from the repository root.' \
  --trigger 'Before changing web code.' \
  --evidence 'User correction in task session.')

corrections="$TMP_REPO/.agent/corrections.jsonl"
[ "$(wc -l < "$corrections" | tr -d ' ')" = 1 ] || fail 'expected one correction event'
assert_file_contains "$corrections" '"id":"corr-'
assert_file_contains "$corrections" "\"repo\":\"$repo_id\""
assert_file_contains "$corrections" '"created":"'
assert_file_contains "$corrections" '"kind":"explicit_correction"'
assert_file_contains "$corrections" '"summary":"Run tests from the repository root."'
assert_file_contains "$corrections" '"trigger":"Before changing web code."'
assert_file_contains "$corrections" '"evidence":"User correction in task session."'
assert_file_contains "$corrections" '"status":"candidate"'
assert_file_contains "$corrections" '"confidence":"explicit"'
assert_file_contains "$corrections" '"secret_checked":true'

(cd "$TMP_REPO" && bash "$CAPTURE" \
  --kind review_finding \
  --summary 'token=super-secret-value' \
  --trigger 'During review.' \
  --evidence 'Review note.')
[ "$(wc -l < "$corrections" | tr -d ' ')" = 1 ] || fail 'secret correction was written'

(cd "$TMP_REPO" && bash "$CAPTURE" --kind explicit_correction --summary 'Run tests from the repository root.' --trigger 'Before changing web code.' --evidence 'User correction in task session.')
[ "$(wc -l < "$corrections" | tr -d ' ')" = 1 ] || fail 'duplicate correction was written'
correction_id="$(sed -n 's/.*\"id\":\"\([^\"]*\)\".*/\1/p' "$corrections")"
(cd "$TMP_REPO" && bash "$ROOT/skills/dev-learn/scripts/transition-correction.sh" --id "$correction_id" --status confirmed)
assert_file_contains "$corrections" '"correction_id":"'
assert_file_contains "$corrections" '"status":"confirmed"'
if (cd "$TMP_REPO" && printf 'bad\n' | memory_atomic_replace '.agent/../README.md'); then
  fail 'path traversal was accepted'
fi

(cd "$TMP_REPO" && bash "$STATE_CAPTURE")
state="$TMP_REPO/.agent/state.md"
[ -f "$state" ] || fail 'state capture did not create .agent/state.md'
assert_file_contains "$state" '# Project State'
assert_file_contains "$state" '<!-- GENERATED:START -->'
assert_file_contains "$state" "Repository: \`$repo_id\`"
assert_file_contains "$state" 'Captured at (UTC): `'
assert_file_contains "$state" 'Branch: `'
assert_file_contains "$state" 'HEAD: `'
assert_file_contains "$state" 'Changed files: `0`'
assert_file_contains "$state" 'Changed top-level areas: `none`'
assert_file_contains "$state" 'Next-action reminder: `Review the curated next action before continuing.`'
assert_file_contains "$state" '<!-- CURATED:START -->'
assert_file_contains "$state" '## Current goal'
assert_file_contains "$state" '## Phase'
assert_file_contains "$state" '## Blockers'
assert_file_contains "$state" '## Decisions'
assert_file_contains "$state" '## Next action'
assert_file_contains "$state" '<!-- CURATED:END -->'

curated_goal='Keep the release checklist current.'
CURATED_GOAL="$curated_goal" awk '
  /<!-- CURATED:START -->/ {
    print
    print "## Current goal"
    print ENVIRON["CURATED_GOAL"]
    next
  }
  { print }
' "$state" > "$state.updated"
mv "$state.updated" "$state"
(cd "$TMP_REPO" && bash "$STATE_CAPTURE")
assert_file_contains "$state" "$curated_goal"

for area in alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima; do
  mkdir -p "$TMP_REPO/$area"
  printf '%s\n' "$area" > "$TMP_REPO/$area/change.txt"
done
(cd "$TMP_REPO" && bash "$STATE_CAPTURE")
assert_file_contains "$state" 'Changed files: `12`'
assert_file_contains "$state" 'Changed top-level areas: `alpha, bravo, charlie, delta, echo, foxtrot, golf, hotel, india, juliet` (+2 more)'
assert_file_not_contains "$state" 'kilo, lima'

HOOK_REPO="$(mktemp -d "${TMPDIR:-/tmp}/dev-learn-hook-test.XXXXXX")"
HOOK_REPO="$(cd "$HOOK_REPO" && pwd -P)"
git -C "$HOOK_REPO" init -q
git -C "$HOOK_REPO" config user.email test@example.invalid
git -C "$HOOK_REPO" config user.name "Dev Learn Test"
touch "$HOOK_REPO/README.md"
git -C "$HOOK_REPO" add README.md
git -C "$HOOK_REPO" commit -qm initial
(cd "$HOOK_REPO" && bash "$OBSERVATION_CAPTURE")
[ ! -e "$HOOK_REPO/.agent" ] || fail 'observation capture wrote to a repo without .agent/config.yml'
(cd "$HOOK_REPO" && bash "$OBSERVATION_CAPTURE" --force)
[ -s "$HOOK_REPO/.agent/observations.jsonl" ] || fail 'observation capture did not append an event'
[ -f "$HOOK_REPO/.agent/state.md" ] || fail 'observation capture did not invoke state capture'

# Opt-in via the main checkout: a linked worktree without its own config still captures.
WT_MAIN="$(mktemp -d "${TMPDIR:-/tmp}/dev-learn-wt-test.XXXXXX")"
WT_MAIN="$(cd "$WT_MAIN" && pwd -P)"
trap 'rm -rf "$TMP_REPO" "$HOOK_REPO" "$WT_MAIN"' EXIT
git -C "$WT_MAIN" init -q
git -C "$WT_MAIN" config user.email test@example.invalid
git -C "$WT_MAIN" config user.name "Dev Learn Test"
git -C "$WT_MAIN" commit -q --allow-empty -m initial
mkdir "$WT_MAIN/.agent" && : > "$WT_MAIN/.agent/config.yml"
git -C "$WT_MAIN" worktree add -q "$WT_MAIN/.worktrees/t1" -b t1
(cd "$WT_MAIN/.worktrees/t1" && bash "$OBSERVATION_CAPTURE")
[ -s "$WT_MAIN/.worktrees/t1/.agent/observations.jsonl" ] || fail 'capture ignored config in the main checkout'

printf 'dev-learn memory primitives and state capture: PASS\n'
