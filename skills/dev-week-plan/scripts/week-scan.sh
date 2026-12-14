#!/usr/bin/env bash
# week-scan — repository state for dev-week-plan Phase 1 / Phase 3.
#
# Reports the things a period plan needs and a ticket board cannot tell you:
# leftover worktrees and stashes, branches nobody touched, and the files most
# likely to make two concurrent lanes conflict.
#
# Usage:
#   week-scan.sh                 # everything (both sections)
#   week-scan.sh --state         # worktrees, stashes, stale branches
#   week-scan.sh --hotspots      # collision-surface ranking only
#   week-scan.sh --state --hotspots   # both, same as passing neither
#   week-scan.sh --since 60      # branch staleness / churn window in days (default 30)
#
# Read-only. Never mutates the repository.
set -uo pipefail

SINCE_DAYS=30
# Section flags are ADDITIVE opt-ins, not exclusive selectors. Written as
# "--state turns hotspots off" they cancel each other when both are passed,
# and the script exits 0 having printed nothing — indistinguishable from a
# clean repo.
STATE_REQ=0
HOTSPOTS_REQ=0

while [ $# -gt 0 ]; do
  case "$1" in
    --state)    STATE_REQ=1 ;;
    --hotspots) HOTSPOTS_REQ=1 ;;
    --since)
      shift
      case "${1:-}" in
        ''|*[!0-9]*)
          # Without this, `--since --hotspots` eats the next flag as its value:
          # the flag never reaches the parser and the window is garbage.
          # Format string must not lead with '--', printf parses that as an option.
          printf '%s\n' "--since requires a number of days, got: ${1:-<missing>}" >&2
          exit 2 ;;
      esac
      SINCE_DAYS="$1" ;;
    -h|--help)  sed -n '2,16p' "$0"; exit 0 ;;
    *)          printf 'unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done

if [ "$STATE_REQ" -eq 0 ] && [ "$HOTSPOTS_REQ" -eq 0 ]; then
  WANT_STATE=1; WANT_HOTSPOTS=1          # no selector given: everything
else
  WANT_STATE="$STATE_REQ"; WANT_HOTSPOTS="$HOTSPOTS_REQ"
fi

git rev-parse --git-dir >/dev/null 2>&1 || { printf 'not a git repository\n' >&2; exit 1; }

ROOT="$(git rev-parse --show-toplevel)"
# Per-worktree agent/session scratch that is never real work. Kept identical to
# the pattern dev-doctor uses, so the two tools cannot disagree about whether the
# same worktree is dirty.
NOISE_RE='^?? \.agent/\|^?? \.serena'
DEFAULT_BRANCH="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')"
DEFAULT_BRANCH_GUESSED=0
if [ -z "$DEFAULT_BRANCH" ]; then
  # No origin/HEAD (no remote, or nobody ran `git remote set-head origin -a`).
  # Falling back to the invoking branch measures every worktree against whatever
  # happened to be checked out, which is silently wrong lane-planning input.
  DEFAULT_BRANCH="$(git branch --show-current)"
  DEFAULT_BRANCH_GUESSED=1
fi
# An unresolvable default branch must not silently become an empty revision:
# `rev-list --count "..$br"` then means "<this worktree's HEAD>..$br", which is
# the branch compared against itself and reports 0 for every worktree, however
# far ahead they really are. The command succeeds, so no fallback would fire.
if [ -z "$DEFAULT_BRANCH" ] || ! git rev-parse --verify -q "$DEFAULT_BRANCH" >/dev/null 2>&1; then
  DEFAULT_BRANCH=""
  printf 'warning: cannot resolve a default branch (no origin/HEAD, detached HEAD); AHEAD reported as "-"\n' >&2
fi

hr() { printf '\n== %s ==\n' "$1"; }

if [ "$WANT_STATE" -eq 1 ]; then
  hr "worktrees"
  # A squash-merging repo leaves branches permanently "ahead" of the mainline, so
  # the ahead count below is NOT evidence of unmerged work. Diff before deciding:
  #   git diff <default>...<branch> --stat
  if [ -n "$DEFAULT_BRANCH" ] && [ "$DEFAULT_BRANCH_GUESSED" -eq 1 ]; then
    printf 'warning: no origin/HEAD — AHEAD is measured against "%s" (the invoking branch), not a confirmed mainline.\n' "$DEFAULT_BRANCH" >&2
  fi
  printf '%-38s %-40s %-6s %-6s %s\n' WORKTREE BRANCH AHEAD DIRTY LAST
  git worktree list --porcelain \
    | awk '/^worktree /{print substr($0,10)}' \
    | while IFS= read -r wt; do
        label="${wt#"$ROOT"/}"
        [ "$wt" = "$ROOT" ] && label='(main checkout)'
        # A directory deleted without `git worktree remove` still appears here.
        # Skipping it hides exactly the abandoned worktree this report exists for,
        # and its unsaved work is the least recoverable of any case.
        if [ ! -d "$wt" ]; then
          printf '%-38s %-40s %-6s %-6s %s\n' "$label" 'MISSING — git worktree prune' '-' '?' '-'
          continue
        fi
        # `||` must sit OUTSIDE the substitution: on an unborn repo `rev-parse
        # --abbrev-ref HEAD` prints "HEAD" to stdout *and* exits 128, so an inner
        # `|| echo '?'` appends rather than replaces and $br becomes "HEAD\n?",
        # which breaks the row across two lines.
        br="$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null)" || br='?'
        [ -n "$br" ] || br='?'
        if [ -n "$DEFAULT_BRANCH" ]; then
          ahead="$(git -C "$wt" rev-list --count "$DEFAULT_BRANCH..$br" 2>/dev/null || echo '-')"
        else
          ahead='-'
        fi
        # Distinguish "git could not read this worktree" from "worktree is clean".
        # Piping a failed `status` into grep yields an empty stream, which counts
        # as 0 — so a broken worktree holding real uncommitted work reports DIRTY 0,
        # the exact loss this script exists to surface.
        if st="$(git -C "$wt" status --porcelain 2>/dev/null)"; then
          dirty="$(printf '%s' "$st" | grep -cv "$NOISE_RE" || true)"
        else
          dirty='?'
        fi
        last="$(git -C "$wt" log -1 --format='%cs' 2>/dev/null)" || last='-'
        [ -n "$last" ] || last='-'
        printf '%-38s %-40s %-6s %-6s %s\n' "$label" "$br" "$ahead" "$dirty" "$last"
      done
  printf '\nnote: DIRTY "?" means git could not read that worktree — treat as unknown, not clean.\n'
  printf 'note: if this repo squash-merges, AHEAD stays nonzero forever on merged branches.\n'
  printf '      Confirm with a TWO-dot diff: git diff <default>..<branch> --stat (empty => nothing outstanding).\n'
  printf '      Three-dot (...) measures from the merge-base, which a squash does not move, so it\n'
  printf '      reports merged work as outstanding. git cherry has the same flaw: patch-ids of the\n'
  printf '      pre-squash commits never match the combined squash commit.\n'

  hr "stashes"
  if [ -n "$(git stash list 2>/dev/null)" ]; then
    git stash list --format='%gd  %cs  %s'
    printf '\nnote: a stash is invisible to every other session. Land it or drop it.\n'
  else
    printf 'none\n'
  fi

  hr "branches with no commit in ${SINCE_DAYS}d"
  cutoff="$(date -d "-${SINCE_DAYS} days" +%Y-%m-%d 2>/dev/null \
            || date -v-"${SINCE_DAYS}"d +%Y-%m-%d 2>/dev/null || echo '')"
  if [ -n "$cutoff" ]; then
    git for-each-ref --sort=committerdate --format='%(committerdate:short) %(refname:short)' refs/heads \
      | awk -v c="$cutoff" '$1 < c'
    printf '(cutoff %s)\n' "$cutoff"
  else
    printf 'skipped: no usable date(1)\n'
  fi
fi

if [ "$WANT_HOTSPOTS" -eq 1 ]; then
  hr "collision hotspots — largest tracked files"
  # Size is the cheap proxy for "two lanes will conflict here".
  # No `xargs -r`: that is a GNU extension and BSD/macOS xargs rejects the whole
  # invocation, silently emptying this section. BSD xargs already skips on empty input.
  git ls-files -z \
    | xargs -0 wc -l 2>/dev/null \
    | sort -rn | sed '/ total$/d' | head -15

  hr "collision hotspots — most-churned files (${SINCE_DAYS}d)"
  git log --since="${SINCE_DAYS} days ago" --format='' --name-only \
    | sed '/^$/d' | sort | uniq -c | sort -rn | head -15

  printf '\nA file appearing in both lists is a lane boundary: give it one exclusive owner.\n'
fi
