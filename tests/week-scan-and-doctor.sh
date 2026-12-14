#!/usr/bin/env bash
# Regression tests for skills/dev-week-plan/scripts/week-scan.sh and
# skills/dev-doctor/scripts/doctor.sh.
#
# Every case below reproduces a defect that shipped once and that shellcheck +
# bash -n both passed cleanly. Each asserts the CORRECTED behaviour, so reverting
# a fix turns the test red rather than going unnoticed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WEEK_SCAN="$ROOT/skills/dev-week-plan/scripts/week-scan.sh"
DOCTOR="$ROOT/skills/dev-doctor/scripts/doctor.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-scan-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

fails=0
check() { # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then printf '  ok   %s\n' "$1"
  else printf '  FAIL %s: expected [%s], got [%s]\n' "$1" "$2" "$3"; fails=$((fails+1)); fi
}

repo="$TMP/repo"
mkdir -p "$repo"
git -C "$repo" init -q -b main
git -C "$repo" config user.email t@example.com
git -C "$repo" config user.name  t
echo base > "$repo/a"; git -C "$repo" add -A; git -C "$repo" commit -qm base

echo "week-scan.sh"

# Additive section flags. Written as mutually-cancelling toggles, passing both
# printed nothing and exited 0 — indistinguishable from a clean repo.
both="$(cd "$repo" && bash "$WEEK_SCAN" --state --hotspots 2>/dev/null | grep -c '^== ')"
check "--state --hotspots prints all 5 sections" 5 "$both"
state_only="$(cd "$repo" && bash "$WEEK_SCAN" --state 2>/dev/null | grep -c '^== ')"
check "--state prints 3 sections"                3 "$state_only"
hot_only="$(cd "$repo" && bash "$WEEK_SCAN" --hotspots 2>/dev/null | grep -c '^== ')"
check "--hotspots prints 2 sections"             2 "$hot_only"
default="$(cd "$repo" && bash "$WEEK_SCAN" 2>/dev/null | grep -c '^== ')"
check "no flags prints all 5 sections"           5 "$default"

# --since used to swallow the following token, so `--since --hotspots` consumed
# the flag as its value and produced a garbage window with no error.
(cd "$repo" && bash "$WEEK_SCAN" --since --hotspots >/dev/null 2>&1); rc=$?
check "--since <flag> rejected"    2 "$rc"
(cd "$repo" && bash "$WEEK_SCAN" --since abc >/dev/null 2>&1); rc=$?
check "--since <non-numeric> rejected" 2 "$rc"
(cd "$repo" && bash "$WEEK_SCAN" --since 5 >/dev/null 2>&1); rc=$?
check "--since <number> accepted"  0 "$rc"

# An unborn repo makes `rev-parse --abbrev-ref HEAD` print "HEAD" AND exit 128.
# With `|| echo '?'` inside the substitution the two concatenated and the row
# broke across two lines.
unborn="$TMP/unborn"; mkdir -p "$unborn"; git -C "$unborn" init -q -b main
rows="$(cd "$unborn" && bash "$WEEK_SCAN" --state 2>/dev/null | sed -n '/^WORKTREE/,/^$/p' | grep -c 'main checkout')"
check "unborn repo emits exactly one worktree row" 1 "$rows"

# A worktree whose directory was deleted without `git worktree remove` must be
# reported, not skipped — its unsaved work is the least recoverable of any case.
git -C "$repo" worktree add -q "$TMP/gone" -b gone
echo dirty > "$TMP/gone/uncommitted.txt"
rm -rf "$TMP/gone"
missing="$(cd "$repo" && bash "$WEEK_SCAN" --state 2>/dev/null | grep -c 'MISSING')"
check "deleted worktree dir reported as MISSING" 1 "$missing"

echo "doctor.sh"

# Outside a repo every git check silently fell through to its own fallback and
# the run still ended "no blocking issues".
nogit="$TMP/nogit"; mkdir -p "$nogit"
out="$(cd "$nogit" && bash "$DOCTOR" 2>&1)"
check "non-repo says checks are skipped" 1 "$(printf '%s' "$out" | grep -c 'not a git repository')"

# The agenda-freshness regex required a literal colon, so this style reported as
# undated. All three markers below must resolve.
mkdir -p "$repo/docs/jira/alpha" "$repo/docs/jira/beta" "$repo/docs/jira/gamma"
printf '> **Last synced 2026-08-07** — no colon\n'  > "$repo/docs/jira/alpha/agenda.md"
printf '> **Last synced:** 2026-08-05 — colon\n'    > "$repo/docs/jira/beta/agenda.md"
printf 'Last synced: 2026-08-01 — plain\n'          > "$repo/docs/jira/gamma/agenda.md"
dout="$(cd "$repo" && bash "$DOCTOR" 2>&1)"
check "colon-less agenda date parsed" 1 "$(printf '%s' "$dout" | grep -c 'alpha last synced 2026-08-07')"
check "bold-colon agenda date parsed" 1 "$(printf '%s' "$dout" | grep -c 'beta last synced 2026-08-05')"
check "plain agenda date parsed"      1 "$(printf '%s' "$dout" | grep -c 'gamma last synced 2026-08-01')"
check "no agenda reported undated"    0 "$(printf '%s' "$dout" | grep -c "has no 'Last synced' date")"

# The generic agenda_dir (docs/agenda) is scanned the same way as legacy docs/jira.
mkdir -p "$repo/docs/agenda/delta"
printf '> **Last synced:** 2026-08-09 — generic dir\n' > "$repo/docs/agenda/delta/agenda.md"
aout="$(cd "$repo" && bash "$DOCTOR" 2>&1)"
check "docs/agenda last-synced parsed" 1 "$(printf '%s' "$aout" | grep -c 'delta last synced 2026-08-09')"

# .agent/ session scratch is not real work. doctor.sh lacked the filter that
# week-scan.sh had, so the two disagreed about the same worktree.
git -C "$repo" worktree add -q "$TMP/noise" -b noise
mkdir -p "$TMP/noise/.agent"; echo state > "$TMP/noise/.agent/state.md"
nout="$(cd "$repo" && bash "$DOCTOR" 2>&1)"
check "session scratch is not counted dirty" 0 "$(printf '%s' "$nout" | grep -c 'with uncommitted changes')"
wdirty="$(cd "$repo" && bash "$WEEK_SCAN" --state 2>/dev/null | awk '$1 ~ /noise/ {print $4}')"
check "week-scan agrees scratch is clean"    0 "$wdirty"

# A registered worktree with a deleted directory must fail the run, never be
# folded into an "all clean" verdict it was never inspected for.
mout="$(cd "$repo" && bash "$DOCTOR" 2>&1)"
check "missing worktree dir fails doctor" 1 "$(printf '%s' "$mout" | grep -c 'directory is gone')"

# Roadmap: a phase marked done without evidence is an unevidenced claim, empty
# closure criteria are an unverifiable promise, and an unparseable status is a
# table doctor cannot reason about — all three must fail the run.
mkdir -p "$repo/.agent"
cat > "$repo/.agent/roadmap.md" <<'EOF'
# Roadmap — v2

## Phases

| Phase | Outcome | Closure criteria | Status | Evidence |
|---|---|---|---|---|
| P1 | Auth hardening | 2FA enforced on staff logins | done | |
| P2 | Export redesign | Export handles 10k rows | in progress | PR #42 |
| P3 | Billing cleanup | | planned | — |
| P4 | Search | Reindex completes in 1h | complete | PR #7 |
EOF

# Intent home: a malformed status line and a shipped intent without an Outcome
# record are unevidenced or unreadable claims and fail; a long-accepted intent
# with nothing behind it is only reported. The old date must be computed, not
# hardcoded, so the staleness check stays true whenever the test runs.
old_date="$(date -v-40d +%F 2>/dev/null || date -d '40 days ago' +%F)"
mkdir -p "$repo/intent"
cat > "$repo/intent/$old_date-shipped-bare.md" <<EOF
# Intent: Shipped without record

Status: shipped
Date: $old_date

## Problem

x

## Outcome record

EOF
cat > "$repo/intent/2026-01-01-malformed.md" <<'EOF'
# Intent: Malformed status

Status: maybe

## Problem

x
EOF
cat > "$repo/intent/$old_date-stalled.md" <<EOF
# Intent: Stalled accepted

Status: accepted
Date: $old_date
Ticket: —   <!-- tracker key when the tracker is the system of record; else leave -->

## Problem

x

## Outcome record

EOF

# One doctor run covers the roadmap, the orphan plan dir, and the intent home:
# every fixture above exists before it fires.
mkdir -p "$repo/docs/plans/2026-09-01-orphan"
rout="$(cd "$repo" && bash "$DOCTOR" 2>&1)"
check "done-without-evidence fails"        1 "$(printf '%s' "$rout" | grep -c 'P1 is marked done without evidence')"
check "empty closure criteria fail"         1 "$(printf '%s' "$rout" | grep -c 'P3 has no closure criteria')"
check "unrecognizable status fails"         1 "$(printf '%s' "$rout" | grep -c 'P4 has an unrecognizable status')"
check "valid row raises no complaint"       0 "$(printf '%s' "$rout" | grep -c 'P2')"
check "roadmap presence reported"           1 "$(printf '%s' "$rout" | grep -c 'roadmap present')"
check "orphan plan dir reported as info"   1 "$(printf '%s' "$rout" | grep -c 'docs/plans/2026-09-01-orphan is not referenced')"
check "shipped without outcome record fails" 1 "$(printf '%s' "$rout" | grep -c 'shipped without an Outcome record')"
check "malformed status fails"               1 "$(printf '%s' "$rout" | grep -c 'malformed status')"
# The message substring is matched, not the word 'stalled': the fixture's
# filename contains it, so a filename echo alone would satisfy a weaker grep.
check "stalled accepted intent reported"     1 "$(printf '%s' "$rout" | grep -c 'no ticket and no outcome')"
check "intent count reported"                1 "$(printf '%s' "$rout" | grep -c '3 intent(s) in intent/')"

echo ""
if [ "$fails" -eq 0 ]; then printf 'week-scan + doctor regressions: PASS\n'; exit 0
else printf 'week-scan + doctor regressions: %s FAILURE(S)\n' "$fails"; exit 1; fi
