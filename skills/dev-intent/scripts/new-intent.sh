#!/usr/bin/env bash
# dev-intent — deterministic scaffolding for intent/ proto-specs.
#
# The judgment half (brainstorm, filling sections, correcting) is the agent's
# job in SKILL.md. This script guarantees only the parts that must never drift:
# the filename, the date, the author, and the machine-parseable "Status:" line
# that dev-doctor greps for.
#
# Usage:
#   bash scripts/new-intent.sh "<title>"   # scaffold intent/<date>-<slug>.md
#   bash scripts/new-intent.sh --list      # status table for intent/
#   bash scripts/new-intent.sh --help
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
INTENT_DIR="$REPO_ROOT/intent"
TEMPLATE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/templates/intent.md"

usage() { sed -n '2,12p' "$0"; }

# Byte-based tr on UTF-8 titles: non-ASCII letters collapse to '-'. A Cyrillic
# title therefore yields an empty slug and is rejected with a message instead
# of silently producing intent/2026-09-08-.md.
slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' \
    | tr -cs '[:alnum:]' '-' | sed 's/^-*//; s/-*$//' | cut -c1-60
}

list_intents() {
  [ -d "$INTENT_DIR" ] || { echo "no intent/ directory yet"; exit 0; }
  local found=0
  for f in "$INTENT_DIR"/*.md; do
    [ -f "$f" ] || continue
    found=1
    # Missing Status/heading lines are reported, not defaulted away: a
    # malformed intent is exactly what the next stage must not consume.
    status="$(grep -m1 -E '^Status: ' "$f" | sed 's/^Status: *//' | tr -d '\r' || true)"
    title="$(grep -m1 -E '^# Intent: ' "$f" | sed 's/^# Intent: *//' | tr -d '\r' || true)"
    printf '%s\t%s\t%s\n' "$(basename "$f")" "${status:-MISSING-STATUS}" "${title:-<untitled>}"
  done
  [ "$found" = 1 ] || echo "no intents in $INTENT_DIR"
  exit 0
}

case "${1:-}" in
  --list) list_intents ;;
  --help|-h) usage; exit 0 ;;
  "") echo 'usage: new-intent.sh "<title>" | --list | --help' >&2; exit 2 ;;
esac

TITLE="$1"
[ -f "$TEMPLATE" ] || { echo "template missing: $TEMPLATE" >&2; exit 1; }
SLUG="$(slugify "$TITLE")"
[ -n "$SLUG" ] || { echo "title produces an empty slug — use latin characters in the title" >&2; exit 2; }
DATE="$(date +%F)"
AUTHOR="$(git config user.name 2>/dev/null || true)"
AUTHOR="${AUTHOR:-${USER:-unknown}}"
FILE="$INTENT_DIR/$DATE-$SLUG.md"

# Refuse to overwrite: two ideas slugging identically on one date is a naming
# collision the human should see, not a silent clobber of the first draft.
[ -f "$FILE" ] && { echo "already exists: $FILE" >&2; exit 1; }
mkdir -p "$INTENT_DIR"

# ENVIRON over -v: awk's -v processes backslash escapes in values, and a title
# containing one would silently corrupt the scaffold. Print field values
# literally rather than interpreting them as replacement strings or templates.
TITLE="$TITLE" AUTHOR="$AUTHOR" DATE="$DATE" awk '
  $0 == "# Intent: <title>" { print "# Intent: " ENVIRON["TITLE"]; next }
  $0 == "Author: <author>" { print "Author: " ENVIRON["AUTHOR"]; next }
  $0 == "Date: <date>" { print "Date: " ENVIRON["DATE"]; next }
  { print }
' "$TEMPLATE" > "$FILE"

printf 'wrote %s\nStatus: draft — a human flips it to accepted\n' "$FILE"
