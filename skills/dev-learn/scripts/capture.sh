#!/usr/bin/env bash
# dev-learn capture — deterministic signal scrape (run at session Stop or manually).
# Appends one raw observation per run to .agent/observations.jsonl for /dev-learn
# to distill into .agent/memory.md. Zero deps (bash 3.2+ and git).
#
# Privacy: stores only DERIVED signals — branch name, commit count, a
# conventional-vs-plain flag, merge count, and changed top-level dirs. It does
# NOT store commit messages, diffs, or any file contents, so no secrets leak.
#
# Opt-in: captures only where .agent/config.yml exists (the repo ran /dev-init),
# in this worktree or in the main checkout. Any other repo is left untouched —
# not even .agent/ is created. Pass --force to capture anyway (manual runs).
#
# Never crashes the session: on any error it exits 0 without advancing state, so
# the next run retries. State: a per-branch marker .agent/.last-capture-<branch>
# holds that branch's last-captured HEAD. Both .agent/observations.jsonl and the
# .last-capture-* markers are machine-local scratch — gitignore them (see README).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
cd "$ROOT" || exit 0
AGENT="$ROOT/.agent"; OBS="$AGENT/observations.jsonl"

if [ "${1:-}" != "--force" ] && [ ! -f "$AGENT/config.yml" ]; then
  # Linked worktree whose config lives only in the main checkout still counts.
  COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
  [ -f "$(dirname "$COMMON")/.agent/config.yml" ] || exit 0
fi
mkdir -p "$AGENT" || exit 0

HEAD="$(git rev-parse HEAD 2>/dev/null)" || exit 0
BRANCH="$(git branch --show-current 2>/dev/null)"

# Per-branch marker: a single global marker double-counts across branches (the
# two-dot range is graph reachability, not "since I last looked here"). Key the
# marker by branch, with the name sanitized to a safe filename.
mark_key="${BRANCH:-_detached}"
mark_key="$(printf '%s' "$mark_key" | tr -c 'A-Za-z0-9._-' '_')"
MARK="$AGENT/.last-capture-$mark_key"

# Determine the revision RANGE. Use this branch's marker only if it is a real
# ancestor of HEAD (guards rebases / pruned history / a stale marker after a
# reset). Otherwise scan the last up-to-5 commits via an explicit range (a bare
# "-5" is invalid for `git diff` and means "5 merges anywhere" for
# `git log --merges`, so never use it).
SINCE="$(cat "$MARK" 2>/dev/null || true)"
if [ -n "$SINCE" ] && git merge-base --is-ancestor "$SINCE" "$HEAD" 2>/dev/null; then
  RANGE="$SINCE..$HEAD"
else
  BASE="$(git rev-parse --verify -q "$HEAD~5" 2>/dev/null || git rev-list --max-parents=0 "$HEAD" 2>/dev/null | tail -1)"
  if [ -n "$BASE" ] && [ "$BASE" != "$HEAD" ]; then RANGE="$BASE..$HEAD"; else RANGE="$HEAD"; fi
fi

# Portable array fill (mapfile is bash 4+; macOS stock bash is 3.2).
SUBS=()
while IFS= read -r line; do SUBS+=("$line"); done < <(git log --no-merges --format='%s' "$RANGE" 2>/dev/null | head -20)
if [ "${#SUBS[@]}" -eq 0 ]; then
  echo "$HEAD" > "$MARK" 2>/dev/null || true
  bash "$(dirname "${BASH_SOURCE[0]}")/capture-state.sh" >/dev/null 2>&1 || true
  exit 0
fi   # nothing new

conv=0; total=0
for s in "${SUBS[@]}"; do
  total=$((total + 1))
  [[ "$s" =~ ^(feat|fix|chore|docs|refactor|test|perf|ci|build|style)(\(.+\))?!?:\  ]] && conv=$((conv + 1))
done
commit_convention=plain
[ "$total" -gt 0 ] && [ "$conv" -ge $(( (total + 1) / 2 )) ] && commit_convention=conventional

branch_kind=other
[[ "$BRANCH" =~ ^[a-z]+/.+ ]] && branch_kind="type/slug"

merges="$(git log --merges --format='%h' "$RANGE" 2>/dev/null | wc -l | tr -d ' ')"
dirs="$(git diff --name-only "$RANGE" 2>/dev/null | awk -F/ 'NF>1{print $1}' | sort -u | head -10 | paste -sd, -)"

ts="$(date -u +%FT%TZ)"
esc(){ printf '%s' "${1:-}" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
line="$(printf '{"ts":"%s","branch":"%s","branch_kind":"%s","commits":%s,"commit_convention":"%s","merges":%s,"changed_dirs":"%s"}' \
  "$ts" "$(esc "$BRANCH")" "$branch_kind" "$total" "$commit_convention" "$merges" "$(esc "$dirs")")"

# Only advance the marker / claim success if the append actually landed — else
# leave the marker so the next run retries, and report the failure (exit 0 so a
# Stop hook never blocks the session).
if printf '%s\n' "$line" >> "$OBS"; then
  echo "$HEAD" > "$MARK" 2>/dev/null || true
  # State is a best-effort continuity aid. It runs only after the observation
  # append has succeeded, and any failure must not alter Stop-hook semantics.
  bash "$SCRIPT_DIR/capture-state.sh" >/dev/null 2>&1 || true
  echo "dev-learn: captured $total commit(s) → .agent/observations.jsonl (run /dev-learn to distill)" >&2
else
  echo "dev-learn: capture write to $OBS failed — marker not advanced, will retry next run" >&2
fi
exit 0
