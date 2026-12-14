#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-}"

RUNNER=""
command -v rtk >/dev/null 2>&1 && RUNNER="rtk"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/agent-test.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
show_stderr() { rg -i 'error|fail|fatal|exception|type|lint|assert|timeout' "$1" | head -120 || true; }

run_check() {
  set +e
  "$@" >"$TMP_DIR/stdout" 2>"$TMP_DIR/stderr"
  status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    echo "verification failed (exit $status)"
    show_stderr "$TMP_DIR/stderr"
    return "$status"
  fi
}

if [ -n "$TARGET" ]; then
  echo "Running targeted test/lint for: $TARGET"
  if [ -n "$RUNNER" ]; then run_check "$RUNNER" npm test -- "$TARGET"; else run_check npm test -- "$TARGET"; fi
else
  echo "No target provided. Running typecheck only."
  if [ -n "$RUNNER" ]; then run_check "$RUNNER" npm run typecheck; else run_check npm run typecheck; fi
fi
