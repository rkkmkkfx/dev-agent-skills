#!/usr/bin/env bash
# dev-doctor — mechanical health checks for a repo using dev-agent-skills.
# Agent-facing companion: /dev-doctor also checks MCP reachability and agenda
# freshness (things bash can't). This script covers the local, deterministic bits.
set -uo pipefail

# Whether this is a git repo at all decides which checks can say anything.
# Falling back to pwd without recording that fact made every git check below
# degrade into its own error fallback, and the run still ended "no blocking
# issues" — a clean bill of health for a directory git cannot even read.
if REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  IS_GIT=1
else
  IS_GIT=0
  REPO_ROOT="$(pwd)"
fi
CONFIG="$REPO_ROOT/.agent/config.yml"
# Per-worktree agent/session scratch, never real work. Identical to week-scan.sh's
# pattern so the two tools cannot disagree about the same worktree.
NOISE_RE='^?? \.agent/\|^?? \.serena'
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
c_red=$'\033[31m'; c_grn=$'\033[32m'; c_dim=$'\033[2m'; c_off=$'\033[0m'
ok(){ printf '%s✓%s %s\n' "$c_grn" "$c_off" "$*"; }
no(){ printf '%s✗%s %s\n' "$c_red" "$c_off" "$*"; FAIL=$((FAIL+1)); }
info(){ printf '%si%s %s\n' "$c_dim" "$c_off" "$*"; }
FAIL=0
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dev-doctor.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
show_stderr() {
  local file="$1"
  rg -i 'error|fail|fatal|invalid|missing|denied|warning' "$file" | head -80 || true
}

echo "dev-doctor · $REPO_ROOT"
[ "$IS_GIT" -eq 0 ] && info "not a git repository — every git-dependent check below is SKIPPED, not passed"

# 1. config presence + validity (delegate to init --validate)
if [ -f "$CONFIG" ]; then
  ok "config present: .agent/config.yml"
  if bash "$here/../../dev-init/scripts/init.sh" --validate >"$TMP_DIR/stdout" 2>"$TMP_DIR/stderr"; then ok "config valid"; else no "config invalid:"; show_stderr "$TMP_DIR/stderr" | sed 's/^/    /'; fi
else
  info "no .agent/config.yml — skills use defaults (run /dev-init to configure)"
fi

# 1b. continuity artifacts (diagnostic only)
[ -f "$REPO_ROOT/.agent/state.md" ] && ok "project state present" || info "no .agent/state.md — run dev-learn capture to create it"
[ -f "$REPO_ROOT/.agent/corrections.jsonl" ] && ok "correction feed present" || info "no .agent/corrections.jsonl — created on first correction"

# 2. protected-branch guard
if [ "$IS_GIT" -eq 1 ]; then
  CUR="$(git branch --show-current 2>/dev/null || echo '')"
  case "$CUR" in
    main|master|staging|production|prod|release) no "on protected branch '$CUR' — branch before committing";;
    "") info "detached HEAD / no branch";;
    *) ok "on work branch '$CUR'";;
  esac
fi

# 3. agenda freshness (configured agenda_dir, plus docs/agenda and legacy docs/jira)
agenda_from_config=""
if [ -f "$CONFIG" ]; then
  agenda_from_config="$(awk '
    $0=="dev-plan-sync:" || $0=="jira-plan-sync:" {f=1; next}
    f && /^[^[:space:]#]/ {f=0}
    f && $1=="agenda_dir:" {print $2; exit}
  ' "$CONFIG" | tr -d '"')"
fi
scan_agenda_dir() {
  local dir="$1"
  [ -n "$dir" ] || return 0
  case "$dir" in
    /*) ;;
    *) dir="$REPO_ROOT/$dir" ;;
  esac
  [ -d "$dir" ] || return 0
  ls "$dir"/*/agenda.md >/dev/null 2>&1 || return 0
  for a in "$dir"/*/agenda.md; do
    # Accept every marker style in the wild: "Last synced: 2026-01-01",
    # "**Last synced:** 2026-01-01", and "**Last synced 2026-01-01**" (no colon).
    # Requiring the colon reported dated agendas as undated.
    d="$(grep -oE 'Last synced[:*[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}' "$a" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)"
    if [ -n "$d" ]; then info "agenda $(basename "$(dirname "$a")") last synced $d — reconcile if stale (>7d)"; else no "agenda $(basename "$(dirname "$a")") has no 'Last synced' date"; fi
  done
}
seen_agenda="|"
for candidate in $agenda_from_config docs/agenda docs/jira; do
  [ -n "$candidate" ] || continue
  case "$seen_agenda" in
    *"|$candidate|"*) continue ;;
  esac
  seen_agenda="${seen_agenda}${candidate}|"
  scan_agenda_dir "$candidate"
done

# 3b. worktree / stash hygiene — abandoned task worktrees are how uncommitted work is lost.
# Extra worktrees are diagnostic only (a busy repo legitimately has several), but a
# worktree git CANNOT READ is a real finding: it may be holding uncommitted work that
# nothing can see. That case fails the run.
if [ "$IS_GIT" -eq 1 ]; then
  wt_count="$(git worktree list --porcelain 2>/dev/null | grep -c '^worktree ' || true)"
  if [ "${wt_count:-0}" -gt 1 ]; then
    dirty_wt=0; unreadable_wt=0; missing_wt=0
    while IFS= read -r wt; do
      [ "$wt" = "$REPO_ROOT" ] && continue
      # A directory removed without `git worktree remove` still lists here. Skipping
      # it silently let it count toward "all clean" while never being checked at all.
      if [ ! -d "$wt" ]; then missing_wt=$((missing_wt+1)); continue; fi
      # An unreadable worktree's `status` fails and yields the same empty output as a
      # clean one. Test the exit status, never the emptiness of the output.
      if st="$(git -C "$wt" status --porcelain 2>/dev/null)"; then
        [ "$(printf '%s' "$st" | grep -cv "$NOISE_RE" || true)" -gt 0 ] && dirty_wt=$((dirty_wt+1))
      else
        unreadable_wt=$((unreadable_wt+1))
      fi
    done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{print substr($0,10)}')
    checked=$((wt_count-1-missing_wt-unreadable_wt))
    if [ "$dirty_wt" -gt 0 ]; then
      info "$((wt_count-1)) extra worktree(s), $dirty_wt with uncommitted changes — run task Teardown, or park the work on a pushed branch"
    elif [ "$checked" -gt 0 ]; then
      info "$((wt_count-1)) extra worktree(s), $checked checked and none dirty — remove any whose task has finished"
    fi
    # Never fold these into a "clean" verdict: neither was inspected.
    [ "$missing_wt" -gt 0 ] && no "$missing_wt worktree(s) registered but their directory is gone — NOT inspected; 'git worktree prune' after confirming nothing unsaved was in them"
    [ "$unreadable_wt" -gt 0 ] && no "$unreadable_wt worktree(s) git cannot read — NOT inspected; may hold unsaved work"
  fi
  stash_count="$(git stash list 2>/dev/null | wc -l | tr -d ' ')"
  [ "${stash_count:-0}" -gt 0 ] && info "$stash_count stash(es) — invisible to every other session; land or drop them"
fi

# 3c. milestone layer — claims without evidence fail the run
# The roadmap table is machine-checked: "| P<n> | outcome | criteria | status | evidence |".
# Empty criteria is a promise nobody can verify; `done` with empty evidence is a claim
# nobody can check. Both are failures, not infos: dev-week-plan promises closure by
# evidence, and this check is what makes that promise enforceable.
ROADMAP="$REPO_ROOT/.agent/roadmap.md"
trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }
if [ -f "$ROADMAP" ]; then
  ok "roadmap present: .agent/roadmap.md"
  phases=0; bad_status=0; bad_criteria=0; bare_done=0
  while IFS='|' read -r _ _pid outcome criteria status evidence _; do
    pid="$(trim "$_pid")"; [ -z "$pid" ] && continue
    phases=$((phases+1))
    status="$(trim "$status")"; status="${status//\*/}"
    criteria="$(trim "$criteria")"; evidence="$(trim "$evidence")"; evidence="${evidence//\*/}"
    case "$status" in
      planned|"in progress"|done|parked) ;;
      *) bad_status=$((bad_status+1)); no "phase $pid has an unrecognizable status '$status' — use planned|in progress|done|parked";;
    esac
    [ -z "$criteria" ] && { bad_criteria=$((bad_criteria+1)); no "phase $pid has no closure criteria — an unverifiable promise"; }
    if [ "$status" = "done" ] && { [ -z "$evidence" ] || [ "$evidence" = "—" ]; }; then
      bare_done=$((bare_done+1)); no "phase $pid is marked done without evidence — closure requires a PR/commit/measurement link"
    fi
  done < <(grep -E '^\|[[:space:]]*P[0-9]+' "$ROADMAP")
  [ "$phases" -gt 0 ] && [ "$bad_status" -eq 0 ] && [ "$bad_criteria" -eq 0 ] && [ "$bare_done" -eq 0 ] \
    && ok "roadmap consistent ($phases phase(s), statuses and evidence parse)"
  # A plan directory no roadmap row mentions is unattributed work — informational:
  # untracked periods legitimately predate the roadmap, but the gap should be seen.
  if [ -d "$REPO_ROOT/docs/plans" ]; then
    for pdir in "$REPO_ROOT"/docs/plans/*/; do
      [ -d "$pdir" ] || continue
      pname="$(basename "$pdir")"
      grep -q "$pname" "$ROADMAP" || info "plan dir docs/plans/$pname is not referenced by the roadmap — attribute it or park the phase"
    done
  fi
else
  info "no .agent/roadmap.md — untracked mode (dev-week-plan can bootstrap one)"
fi

# 3d. intent home — malformed intents and unevidenced shipped claims fail
# `intent/` is the entry artifact of the chain (dev-intent). The Status line must
# exist and be one of the four; `shipped` without an Outcome record is a claim
# with no evidence — the same rule as the roadmap's bare-done rows. Staleness is
# info, not failure: long-running accepted work is legitimate.
INTENT_DIR="$REPO_ROOT/intent"
if [ -d "$INTENT_DIR" ]; then
  # ISO dates compare lexicographically; probe BSD (-v) and GNU (-d) date forms.
  if THIRTY="$(date -v-30d +%F 2>/dev/null || date -d '30 days ago' +%F 2>/dev/null)"; then :; else THIRTY=""; fi
  intents=0
  for f in "$INTENT_DIR"/*.md; do
    [ -f "$f" ] || continue
    intents=$((intents+1))
    name="$(basename "$f")"
    st="$(grep -m1 -E '^Status: ' "$f" | sed 's/^Status: *//' | tr -d '\r' || true)"
    st="${st//\*/}"
    case "$st" in
      draft|accepted|rejected|shipped) ;;
      *) no "intent $name: missing or malformed status line${st:+ (got '$st')} — use draft|accepted|rejected|shipped"; continue;;
    esac
    if [ "$st" = shipped ]; then
      # The Outcome record section must carry a non-comment line.
      outcome="$(sed -n '/^## Outcome record/,$p' "$f" | grep -v '^#' | grep -vE '^[[:space:]]*$' | grep -v '<!--' | head -1 || true)"
      [ -n "$outcome" ] || no "intent $name: shipped without an Outcome record — an unevidenced claim"
    fi
    if [ "$st" = accepted ] && [ -n "$THIRTY" ]; then
      d="$(grep -m1 -E '^Date: ' "$f" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)"
      ticket="$(grep -m1 -E '^Ticket: ' "$f" | sed 's/<!--.*-->//' | sed 's/^Ticket: *//' | sed 's/[[:space:]]*$//' | tr -d '\r' || true)"
      outcome_now="$(sed -n '/^## Outcome record/,$p' "$f" | grep -v '^#' | grep -vE '^[[:space:]]*$' | grep -v '<!--' | head -1 || true)"
      # Lexicographic compare works for ISO dates only when both are non-empty.
      if [ -n "$d" ] && [ "$d" \< "$THIRTY" ] && { [ -z "$ticket" ] || [ "$ticket" = "—" ]; } && [ -z "$outcome_now" ]; then
        info "intent $name: accepted since $d with no ticket and no outcome — stalled? schedule it or reject it"
      fi
    fi
  done
  [ "$intents" -gt 0 ] && info "$intents intent(s) in intent/ — run dev-intent --list for the table"
fi

# 4. tooling
command -v jq >/dev/null 2>&1 && ok "jq present" || info "jq missing (agenda-sync helper needs it)"

echo ""
if [ "$FAIL" -eq 0 ]; then ok "no blocking issues"; else printf "%s✗%s %s issue(s) above\n" "$c_red" "$c_off" "$FAIL"; fi
exit "$FAIL"
