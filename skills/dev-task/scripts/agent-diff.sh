#!/usr/bin/env bash
set -euo pipefail

BASE="${1:-origin/main}"

echo "## Current branch"
git branch --show-current

echo
echo "## Diff stat against $BASE"
git diff --stat "$BASE"...HEAD || true

echo
echo "## Changed files"
git diff --name-only "$BASE"...HEAD || true

echo
echo "## Check whitespace/errors"
git diff --check "$BASE"...HEAD || true
