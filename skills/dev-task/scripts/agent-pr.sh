#!/usr/bin/env bash
set -euo pipefail

TITLE="${1:-}"
BODY_FILE="${2:-}"

if [ -z "$TITLE" ]; then
  echo "Usage: agent-pr.sh '<title>' '<body-file>'"
  exit 1
fi

if [ -z "$BODY_FILE" ] || [ ! -f "$BODY_FILE" ]; then
  echo "Body file is required"
  exit 1
fi

CURRENT_BRANCH="$(git branch --show-current)"
case "$CURRENT_BRANCH" in
  main|master|staging|production|prod|release)
    echo "Refusing to create PR from protected branch: $CURRENT_BRANCH"
    exit 1
    ;;
esac

gh pr create \
  --draft \
  --title "$TITLE" \
  --body-file "$BODY_FILE"
