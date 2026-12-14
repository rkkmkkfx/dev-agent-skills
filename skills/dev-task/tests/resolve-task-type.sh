#!/usr/bin/env bash

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../scripts" && pwd)/resolve-task-type.sh"

assert_type() {
  expected="$1"; explicit="$2"; prompt="$3"
  if ! actual="$(bash "$SCRIPT" "$explicit" "$prompt")"; then
    echo "resolver exited nonzero for: $explicit / $prompt" >&2
    exit 1
  fi
  [ "$actual" = "$expected" ] || {
    echo "expected $expected, got $actual for: $explicit / $prompt" >&2
    exit 1
  }
}

# Every approved explicit canonical type and alias.
assert_type bug bug "Anything"
assert_type feature feature "Anything"
assert_type hotfix hotfix "Anything"
assert_type chore chore "Anything"
assert_type refactor refactor "Anything"
assert_type research research "Anything"
assert_type docs docs "Anything"
assert_type test test "Anything"
assert_type jira jira "Anything"
assert_type bug fix "Anything"
assert_type bug defect "Anything"
assert_type feature enhancement "Anything"
assert_type feature improvement "Anything"
assert_type chore maintenance "Anything"
assert_type chore cleanup "Anything"
assert_type research investigate "Anything"
assert_type research exploration "Anything"
assert_type research spike "Anything"
assert_type docs documentation "Anything"
assert_type test testing "Anything"
assert_type test tests "Anything"

# Every approved inference signal.
assert_type hotfix "" "Urgent customer impact"
assert_type hotfix "" "Production outage affecting checkout"
assert_type hotfix "" "Ship the security patch immediately"
assert_type chore "" "Reproduction outage analysis"
assert_type chore "" "Cybersecurity patch guidance"
assert_type bug "" "Failure in the download flow"
assert_type bug "" "Regression after the release"
assert_type bug "" "Error parsing the response"
assert_type bug "" "Broken customer download"
assert_type feature "" "Add progress events"
assert_type feature "" "Support another export format"
assert_type feature "" "Introduce a retry option"
assert_type refactor "" "Rename the shared client"
assert_type refactor "" "Reorganize the module layout"
assert_type refactor "" "Simplify the request path"
assert_type docs "" "Document the setup flow"
assert_type docs "" "Update the README"
assert_type docs "" "Refresh the contributor guide"
assert_type test "" "Run the test suite"
assert_type test "" "Measure coverage for uploads"
assert_type test "" "Check assertion behavior"
assert_type research "" "Investigate cache behavior"
assert_type research "" "Evaluate the storage options"
assert_type research "" "Compare the two clients"

# Hotfix inference wins over another approved signal.
assert_type hotfix "" "Security patch for a broken production service"

# Explicit canonical types and aliases win over inference.
assert_type feature feature "Urgent production outage"
assert_type bug fix "Introduce the requested behavior"

# No signal, including unapproved legacy inference words, falls back to chore.
assert_type chore "" "Update local tooling"
assert_type chore "" ""
assert_type chore "" "Emergency cleanup"
assert_type chore "" "Implement a new feature"
assert_type chore "" "Fix the bug"
