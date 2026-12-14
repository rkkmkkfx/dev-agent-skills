#!/usr/bin/env bash
# Capture a compact, project-local handoff for the next agent session.
# Generated facts are replaceable; the curated section is always preserved.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=memory-lib.sh
source "$SCRIPT_DIR/memory-lib.sh"

ROOT="$(memory_repo_root)" || exit 0
cd "$ROOT" || exit 0
AGENT="$(memory_agent_dir)" || exit 0
STATE="$AGENT/state.md"
TEMPLATE="$SCRIPT_DIR/../templates/state.md"
mkdir -p "$AGENT" || exit 0

extract_curated_section() {
  awk '
    /<!-- CURATED:START -->/ { started = 1 }
    started { print }
    /<!-- CURATED:END -->/ { ended = 1; exit }
    END { exit !(started && ended) }
  ' "$1"
}

curated_file="$(mktemp "$AGENT/.state-curated.XXXXXX")" || exit 0
trap 'rm -f "$curated_file"' EXIT HUP INT TERM
if [ -f "$STATE" ] && extract_curated_section "$STATE" > "$curated_file"; then
  :
elif [ -f "$TEMPLATE" ] && extract_curated_section "$TEMPLATE" > "$curated_file"; then
  :
else
  exit 0
fi

if [ "$(wc -c < "$curated_file" | tr -d ' ')" -gt 8000 ]; then
  bounded="$(mktemp "$AGENT/.state-bounded.XXXXXX")" || exit 0
  head -c 7850 "$curated_file" > "$bounded"
  printf '\n<!-- CURATED:TRUNCATED at 8KB; distill older content before continuing. -->\n<!-- CURATED:END -->\n' >> "$bounded"
  mv "$bounded" "$curated_file"
fi

repo_id="$(memory_repo_id)" || exit 0
timestamp="$(date -u +%FT%TZ)"
branch="$(git branch --show-current 2>/dev/null || true)"
[ -n "$branch" ] || branch="(detached)"
head="$(git rev-parse HEAD 2>/dev/null)" || exit 0

# The continuity artifacts themselves are excluded: writing this state file
# must not make the next capture report a new project change.
status_paths="$(git status --porcelain --untracked-files=all 2>/dev/null | awk '
  {
    path = substr($0, 4)
    if (path !~ /^\.agent\// && path != "") print path
  }
')"
changed_files="$(printf '%s\n' "$status_paths" | awk 'NF { count++ } END { print count + 0 }')"

# Use diff output as well as status so staged/unstaged tracked changes are
# summarized consistently, while status keeps untracked files represented.
diff_paths="$(git diff --name-only HEAD 2>/dev/null || true)"
area_lines="$({
  printf '%s\n' "$status_paths"
  printf '%s\n' "$diff_paths"
} | awk -F/ '
  NF && $1 != ".agent" {
    if (NF == 1) print "(root)"
    else print $1
  }
' | sort -u)"
area_count="$(printf '%s\n' "$area_lines" | awk 'NF { count++ } END { print count + 0 }')"
area_suffix=""
if [ "$area_count" -eq 0 ]; then
  areas="none"
elif [ "$area_count" -le 10 ]; then
  areas="$(printf '%s\n' "$area_lines" | sed '/^$/d' | paste -sd, - | sed 's/,/, /g')"
else
  areas="$(printf '%s\n' "$area_lines" | sed '/^$/d' | head -10 | paste -sd, - | sed 's/,/, /g')"
  area_suffix=" (+$((area_count - 10)) more)"
fi

memory_atomic_replace '.agent/state.md' <<EOF
# Project State

<!-- GENERATED:START -->
## Generated project facts

- Repository: \`$repo_id\`
- Captured at (UTC): \`$timestamp\`
- Branch: \`$branch\`
- HEAD: \`$head\`
- Changed files: \`$changed_files\`
- Changed top-level areas: \`$areas\`$area_suffix
- Next-action reminder: \`Review the curated next action before continuing.\`
<!-- GENERATED:END -->

$(cat "$curated_file")
EOF
