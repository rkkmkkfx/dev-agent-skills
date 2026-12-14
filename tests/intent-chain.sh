#!/usr/bin/env bash
# Regression tests for skills/dev-intent/scripts/new-intent.sh.
#
# Every case below pins behaviour the deterministic half of dev-intent must
# guarantee: the filename, the date, the author, the machine-parseable Status
# line doctor.sh greps for, and the refusal paths (duplicate slug, title that
# slugs to nothing). Reverting any of these turns the test red.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NEW_INTENT="$ROOT/skills/dev-intent/scripts/new-intent.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-intent-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

fails=0
check() { # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then printf '  ok   %s\n' "$1"
  else printf '  FAIL %s: expected [%s], got [%s]\n' "$1" "$2" "$3"; fails=$((fails+1)); fi
}

repo="$TMP/repo"; mkdir -p "$repo"
git -C "$repo" init -q -b main
git -C "$repo" config user.email t@example.com
git -C "$repo" config user.name "Test Author"

today="$(date +%F)"
out="$(cd "$repo" && bash "$NEW_INTENT" "Claims Status Self-Service 2")"
check "scaffold names the file"           1 "$(printf '%s' "$out" | grep -c "wrote .*$today-claims-status-self-service-2\.md")"
check "scaffold written"                  1 "$([ -f "$repo/intent/$today-claims-status-self-service-2.md" ] && echo 1 || echo 0)"
f="$repo/intent/$today-claims-status-self-service-2.md"
check "author from git config"            1 "$(grep -c '^Author: Test Author$' "$f")"
check "machine-parseable status line"     1 "$(grep -c '^Status: draft$' "$f")"
check "title carried into the heading"    1 "$(grep -c '^# Intent: Claims Status Self-Service 2$' "$f")"

# Byte-based slugification cannot represent a non-latin title; refusing loudly
# beats silently producing intent/<date>-.md.
cyrrc=0; (cd "$repo" && bash "$NEW_INTENT" "Проверка статуса" >/dev/null 2>&1) || cyrrc=$?
check "non-latin title refused" 2 "$cyrrc"

# A title slugging identically on the same date must be refused, not silently
# clobber the first draft.
duprc=0; (cd "$repo" && bash "$NEW_INTENT" "Claims Status Self-Service 2" >/dev/null 2>&1) || duprc=$?
check "duplicate slug refused" 1 "$duprc"

# "&" in a title must survive the scaffold verbatim: gsub's replacement expands
# '&', and a naive substitution turns "Q&A" into "Q<title>A".
(cd "$repo" && bash "$NEW_INTENT" "Search & Filter Q&A" >/dev/null)
amph="$repo/intent/$today-search-filter-q-a.md"
check "ampersand title scaffolded"  1 "$([ -f "$amph" ] && echo 1 || echo 0)"
check "ampersand survives verbatim"  1 "$(grep -c '^# Intent: Search & Filter Q&A$' "$amph")"

(cd "$repo" && bash "$NEW_INTENT" 'Literal <title> <author> <date>' >/dev/null)
check "placeholder text stays literal" 1 "$(grep -Fxc '# Intent: Literal <title> <author> <date>' "$repo/intent/$today-literal-title-author-date.md")"

# --help must print the whole usage block, including its own line.
check "--help shows all three modes" 3 "$(cd "$repo" && bash "$NEW_INTENT" --help | grep -c '^#   bash scripts/new-intent.sh')"

(cd "$repo" && bash "$NEW_INTENT" "Export Redesign" >/dev/null)
check "second intent scaffolded" 1 "$([ -f "$repo/intent/$today-export-redesign.md" ] && echo 1 || echo 0)"

# The Status flip a human performs must survive into --list; the sed is
# deliberately non-in-place so the test is sed-flavour-portable.
sed 's/^Status: draft$/Status: accepted/' "$f" > "$f.new" && mv "$f.new" "$f"
listing="$(cd "$repo" && bash "$NEW_INTENT" --list)"
check "list shows the accepted flip" 1 "$(printf '%s' "$listing" | awk -F'\t' '$1 ~ /claims-status/ && $2 == "accepted" { c++ } END { print c+0 }')"
check "list shows the draft intent"   1 "$(printf '%s' "$listing" | awk -F'\t' '$1 ~ /export-redesign/ && $2 == "draft" { c++ } END { print c+0 }')"

# A missing status line must be reported, not defaulted away — a malformed
# intent is exactly what the next stage must not consume.
printf '# Intent: No status line\n\n## Problem\n\nx\n' > "$repo/intent/$today-no-status.md"
check "missing status reported as MISSING" 1 "$(printf '%s' "$(cd "$repo" && bash "$NEW_INTENT" --list)" | awk -F'\t' '$1 ~ /no-status/ && $2 == "MISSING-STATUS" { c++ } END { print c+0 }')"

# --list on a repo with no intent home is a clean empty state, not an error.
empty="$TMP/empty"; mkdir -p "$empty"; git -C "$empty" init -q -b main
lrc=0; lout="$(cd "$empty" && bash "$NEW_INTENT" --list 2>&1)" || lrc=$?
check "no intent dir lists cleanly" 0 "$lrc"
check "no intent dir says so"        1 "$(printf '%s' "$lout" | grep -c 'no intent/ directory yet')"

echo ""
if [ "$fails" -eq 0 ]; then printf 'intent-chain regressions: PASS\n'; exit 0
else printf 'intent-chain regressions: %s FAILURE(S)\n' "$fails"; exit 1; fi
