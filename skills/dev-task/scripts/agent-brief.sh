#!/usr/bin/env bash
set -euo pipefail

echo "## Git status"
git status --short

echo
echo "## Current branch"
git branch --show-current

echo
echo "## Diff stat"
git diff --stat || true

echo
echo "## Changed files"
git diff --name-only || true
