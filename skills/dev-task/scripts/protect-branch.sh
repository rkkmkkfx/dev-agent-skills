#!/usr/bin/env bash
set -euo pipefail

CURRENT_BRANCH="$(git branch --show-current)"
case "$CURRENT_BRANCH" in
  main|master|staging|production|prod|release)
    echo "Refusing to commit/push on protected branch: $CURRENT_BRANCH"
    exit 1
    ;;
  "")
    echo "Unable to determine current branch"
    exit 1
    ;;
  *)
    echo "OK branch is safe for local work: $CURRENT_BRANCH"
    ;;
esac
