#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INIT="$ROOT/scripts/init.sh"
TMP_REPO="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-init-test.XXXXXX")"
trap 'rm -rf "$TMP_REPO"' EXIT

git -C "$TMP_REPO" init -q

set +e
(cd "$TMP_REPO" && SKILLS=routine,learn ROUTINE_SUBS='web|.|test' bash "$INIT" --env) >"$TMP_REPO/output" 2>&1
rc=$?
set -e

[ "$rc" -eq 0 ] || {
  printf 'expected combined init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/output" >&2
  exit 1
}

config="$TMP_REPO/.agent/config.yml"
[ "$(grep -c '^dev-task:' "$config")" -eq 1 ]
[ "$(grep -c '^dev-learn:' "$config")" -eq 1 ]
[ "$(grep -c '^  state_file: .agent/state.md$' "$config")" -eq 1 ]
[ "$(grep -c '^  corrections_file: .agent/corrections.jsonl$' "$config")" -eq 1 ]
[ "$(grep -c '^  sync_file: .agent/memory-sync.jsonl$' "$config")" -eq 1 ]
[ "$(grep -c '^  startup_rule_limit: 20$' "$config")" -eq 1 ]
[ "$(grep -c '^  spec_gate: risk$' "$config")" -eq 1 ]
[ "$(grep -c '^  plan_review: never$' "$config")" -eq 1 ]
[ "$(grep -c '^  reviewer_cmd:' "$config")" -eq 0 ]

# SDLC gate overrides must round-trip through --env and land in the config.
set +e
(cd "$TMP_REPO" && SKILLS=routine ROUTINE_SPEC_GATE=always ROUTINE_PLAN_REVIEW=risk ROUTINE_REVIEWER_CMD='codex exec -' bash "$INIT" --env) >"$TMP_REPO/output2" 2>&1
rc=$?
set -e

[ "$rc" -eq 0 ] || {
  printf 'expected gate-override init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/output2" >&2
  exit 1
}
[ "$(grep -c '^  spec_gate: always$' "$config")" -eq 1 ]
[ "$(grep -c '^  plan_review: risk$' "$config")" -eq 1 ]
[ "$(grep -c '^  reviewer_cmd: "codex exec -"$' "$config")" -eq 1 ]

# Codex is a valid memory_sources value (schema enum).
set +e
(cd "$TMP_REPO" && SKILLS=learn DEV_LEARN_MEMORY_SOURCES=codex bash "$INIT" --env) >"$TMP_REPO/codex-mem-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected codex memory_sources init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/codex-mem-output" >&2
  exit 1
}
[ "$(grep -c '^  memory_sources: \[codex\]$' "$config")" -eq 1 ]

# supermemory and mem0 are valid memory_sources values (schema enum).
set +e
(cd "$TMP_REPO" && SKILLS=learn DEV_LEARN_MEMORY_SOURCES=supermemory,mem0 bash "$INIT" --env) >"$TMP_REPO/http-mem-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected supermemory,mem0 memory_sources init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/http-mem-output" >&2
  exit 1
}
[ "$(grep -c '^  memory_sources: \[supermemory, mem0\]$' "$config")" -eq 1 ]
sed 's/^dev-task:/routine-developer-task:/' "$config" > "$config.legacy"
mv "$config.legacy" "$config"
(cd "$TMP_REPO" && SKILLS=learn bash "$INIT" --env) >"$TMP_REPO/migration-output" 2>&1
[ "$(grep -c '^dev-task:' "$config")" -eq 1 ]
[ "$(grep -c '^routine-developer-task:' "$config")" -eq 0 ]
[ "$(grep -c '^  spec_gate: always$' "$config")" -eq 1 ]
[ "$(grep -c '^  reviewer_cmd: "codex exec -"$' "$config")" -eq 1 ]

# When both headers exist, the canonical block wins without merging legacy settings.
printf '\nroutine-developer-task:\n  memory_file: legacy-only.md\n  use_jira: true\n' >> "$config"
(cd "$TMP_REPO" && bash "$INIT" --validate) >"$TMP_REPO/validate-output" 2>&1
(cd "$TMP_REPO" && SKILLS=learn bash "$INIT" --env) >"$TMP_REPO/precedence-output" 2>&1
[ "$(grep -c '^dev-task:' "$config")" -eq 1 ]
[ "$(grep -c 'legacy-only.md' "$config")" -eq 0 ]
[ "$(grep -c '^  spec_gate: always$' "$config")" -eq 1 ]

# Canonical plan-sync header is written; SKILLS=jira is a legacy alias of plan.
set +e
(cd "$TMP_REPO" && SKILLS=plan PLAN_TRACKER=github PLAN_SITE=github.com PLAN_OWNER=acme PLAN_REPO=app bash "$INIT" --env) >"$TMP_REPO/plan-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected SKILLS=plan init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/plan-output" >&2
  exit 1
}
[ "$(grep -c '^dev-plan-sync:' "$config")" -eq 1 ]
[ "$(grep -c '^jira-plan-sync:' "$config")" -eq 0 ]
[ "$(grep -c '^  tracker: github$' "$config")" -eq 1 ]
[ "$(grep -c '^  owner: acme$' "$config")" -eq 1 ]
[ "$(grep -c '^  use_tracker:' "$config")" -eq 1 ]
[ "$(grep -c '^  cloud_id:' "$config")" -eq 0 ]

# SKILLS=jira still writes the new header.
set +e
(cd "$TMP_REPO" && SKILLS=jira JIRA_SITE=example.atlassian.net JIRA_CLOUD_ID=11111111-1111-1111-1111-111111111111 bash "$INIT" --env) >"$TMP_REPO/jira-alias-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected SKILLS=jira alias init to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/jira-alias-output" >&2
  exit 1
}
[ "$(grep -c '^dev-plan-sync:' "$config")" -eq 1 ]
[ "$(grep -c '^  tracker: jira$' "$config")" -eq 1 ]
[ "$(grep -c '^  cloud_id: 11111111-1111-1111-1111-111111111111$' "$config")" -eq 1 ]

# Legacy jira-plan-sync: is migrated when another skill is rewritten.
sed 's/^dev-plan-sync:/jira-plan-sync:/' "$config" > "$config.legacy-plan"
mv "$config.legacy-plan" "$config"
(cd "$TMP_REPO" && SKILLS=learn bash "$INIT" --env) >"$TMP_REPO/plan-migration-output" 2>&1
[ "$(grep -c '^dev-plan-sync:' "$config")" -eq 1 ]
[ "$(grep -c '^jira-plan-sync:' "$config")" -eq 0 ]
[ "$(grep -c '^  cloud_id: 11111111-1111-1111-1111-111111111111$' "$config")" -eq 1 ]

# ROUTINE_USE_JIRA still maps to use_tracker.
set +e
(cd "$TMP_REPO" && SKILLS=routine ROUTINE_USE_JIRA=false bash "$INIT" --env) >"$TMP_REPO/use-jira-alias-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected ROUTINE_USE_JIRA alias to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/use-jira-alias-output" >&2
  exit 1
}
[ "$(grep -c '^  use_tracker: false$' "$config")" -eq 1 ]
[ "$(grep -c '^  use_jira:' "$config")" -eq 0 ]

# Reconfiguring plan-sync must not silently repoint a live docs/jira agenda.
sed -i 's|^  agenda_dir:.*|  agenda_dir: docs/jira|' "$config"
[ "$(grep -c '^  agenda_dir: docs/jira$' "$config")" -eq 1 ]
set +e
(cd "$TMP_REPO" && SKILLS=plan PLAN_SITE=example.atlassian.net PLAN_CLOUD_ID=11111111-1111-1111-1111-111111111111 bash "$INIT" --env) >"$TMP_REPO/agenda-keep-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected plan reconfigure to keep agenda_dir, got %s\n' "$rc" >&2
  cat "$TMP_REPO/agenda-keep-output" >&2
  exit 1
}
[ "$(grep -c '^  agenda_dir: docs/jira$' "$config")" -eq 1 ]
[ "$(grep -c '^  agenda_dir: docs/agenda$' "$config")" -eq 0 ]
set +e
(cd "$TMP_REPO" && SKILLS=plan PLAN_AGENDA_DIR=docs/agenda bash "$INIT" --env) >"$TMP_REPO/agenda-override-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected PLAN_AGENDA_DIR override to exit 0, got %s\n' "$rc" >&2
  cat "$TMP_REPO/agenda-override-output" >&2
  exit 1
}
[ "$(grep -c '^  agenda_dir: docs/agenda$' "$config")" -eq 1 ]

# Omitted agenda_dir + a live docs/jira cache → keep docs/jira.
OMIT="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-agenda-omit.XXXXXX")"
git -C "$OMIT" init -q
mkdir -p "$OMIT/.agent" "$OMIT/docs/jira/web"
printf '> **Last synced:** 2026-08-09\n' > "$OMIT/docs/jira/web/agenda.md"
cat > "$OMIT/.agent/config.yml" <<'EOF'
version: 1
jira-plan-sync:
  tracker: jira
  site: example.atlassian.net
  cloud_id: 11111111-1111-1111-1111-111111111111
EOF
set +e
(cd "$OMIT" && SKILLS=plan PLAN_SITE=example.atlassian.net PLAN_CLOUD_ID=11111111-1111-1111-1111-111111111111 bash "$INIT" --env) >"$OMIT/omit-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected omitted agenda_dir to keep docs/jira, got %s\n' "$rc" >&2
  cat "$OMIT/omit-output" >&2
  exit 1
}
[ "$(grep -c '^  agenda_dir: docs/jira$' "$OMIT/.agent/config.yml")" -eq 1 ]
rm -rf "$OMIT"

# --migrate rewrites leftover headers/keys in place and can purge old skill dirs.
MIGRATE_REPO="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-migrate-test.XXXXXX")"
MIGRATE_HOME="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-migrate-home.XXXXXX")"
trap 'rm -rf "$TMP_REPO" "$MIGRATE_REPO" "$MIGRATE_HOME"' EXIT
git -C "$MIGRATE_REPO" init -q
mkdir -p "$MIGRATE_REPO/.agent" \
  "$MIGRATE_REPO/.claude/skills/jira-plan-sync" \
  "$MIGRATE_HOME/.cursor/skills/jira-plan-sync"
cat > "$MIGRATE_REPO/.agent/config.yml" <<'EOF'
version: 1

jira-plan-sync:
  tracker: jira
  site: example.atlassian.net
  cloud_id: 11111111-1111-1111-1111-111111111111
  routing:
    - { path: "projects/**", project: WEB }

routine-developer-task:
  memory_file: .agent/memory.md
  use_jira: true
EOF
echo leftover > "$MIGRATE_REPO/.claude/skills/jira-plan-sync/SKILL.md"
echo leftover > "$MIGRATE_HOME/.cursor/skills/jira-plan-sync/SKILL.md"
mconfig="$MIGRATE_REPO/.agent/config.yml"

set +e
(cd "$MIGRATE_REPO" && HOME="$MIGRATE_HOME" bash "$INIT" --migrate) >"$MIGRATE_REPO/migrate-output" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected --migrate to exit 0, got %s\n' "$rc" >&2
  cat "$MIGRATE_REPO/migrate-output" >&2
  exit 1
}
[ "$(grep -c '^dev-plan-sync:' "$mconfig")" -eq 1 ]
[ "$(grep -c '^jira-plan-sync:' "$mconfig")" -eq 0 ]
[ "$(grep -c '^dev-task:' "$mconfig")" -eq 1 ]
[ "$(grep -c '^routine-developer-task:' "$mconfig")" -eq 0 ]
[ "$(grep -c '^  use_tracker: true$' "$mconfig")" -eq 1 ]
[ "$(grep -c '^  use_jira:' "$mconfig")" -eq 0 ]
[ "$(grep -c '^  memory_file: .agent/memory.md$' "$mconfig")" -eq 1 ]
[ "$(grep -c '^  cloud_id: 11111111-1111-1111-1111-111111111111$' "$mconfig")" -eq 1 ]
[ -f "$MIGRATE_REPO/.agent/config.yml.bak" ]
grep -q 'leftover skill install' "$MIGRATE_REPO/migrate-output"
[ -e "$MIGRATE_REPO/.claude/skills/jira-plan-sync" ]
[ -e "$MIGRATE_HOME/.cursor/skills/jira-plan-sync" ]

# Idempotent: already canonical, no second rewrite required.
set +e
(cd "$MIGRATE_REPO" && HOME="$MIGRATE_HOME" bash "$INIT" --migrate) >"$MIGRATE_REPO/migrate-again" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected second --migrate to exit 0, got %s\n' "$rc" >&2
  cat "$MIGRATE_REPO/migrate-again" >&2
  exit 1
}
grep -q 'already uses canonical headers' "$MIGRATE_REPO/migrate-again"

# Canonical block wins when both headers/keys exist; purge removes leftover installs.
cat > "$mconfig" <<'EOF'
version: 1
dev-plan-sync:
  tracker: jira
  site: keep.example.atlassian.net
  cloud_id: 11111111-1111-1111-1111-111111111111
  routing:
    - { path: "projects/**", project: WEB }
jira-plan-sync:
  site: drop.example.atlassian.net
  cloud_id: 00000000-0000-0000-0000-000000000000
dev-task:
  use_tracker: false
  use_jira: true
  memory_file: keep.md
EOF
set +e
(cd "$MIGRATE_REPO" && HOME="$MIGRATE_HOME" bash "$INIT" --migrate --purge-old-skills) >"$MIGRATE_REPO/migrate-purge" 2>&1
rc=$?
set -e
[ "$rc" -eq 0 ] || {
  printf 'expected --migrate --purge-old-skills to exit 0, got %s\n' "$rc" >&2
  cat "$MIGRATE_REPO/migrate-purge" >&2
  exit 1
}
[ "$(grep -c '^dev-plan-sync:' "$mconfig")" -eq 1 ]
[ "$(grep -c '^jira-plan-sync:' "$mconfig")" -eq 0 ]
[ "$(grep -c 'keep.example.atlassian.net' "$mconfig")" -eq 1 ]
[ "$(grep -c 'drop.example.atlassian.net' "$mconfig")" -eq 0 ]
[ "$(grep -c '^  use_tracker: false$' "$mconfig")" -eq 1 ]
[ "$(grep -c '^  use_jira:' "$mconfig")" -eq 0 ]
[ "$(grep -c '^  memory_file: keep.md$' "$mconfig")" -eq 1 ]
[ ! -e "$MIGRATE_REPO/.claude/skills/jira-plan-sync" ]
[ ! -e "$MIGRATE_HOME/.cursor/skills/jira-plan-sync" ]

EMPTY="$(mktemp -d "${TMPDIR:-/tmp}/dev-agent-migrate-empty.XXXXXX")"
trap 'rm -rf "$TMP_REPO" "$MIGRATE_REPO" "$MIGRATE_HOME" "$EMPTY"' EXIT
git -C "$EMPTY" init -q
set +e
(cd "$EMPTY" && HOME="$MIGRATE_HOME" bash "$INIT" --migrate) >"$EMPTY/out" 2>&1
rc=$?
set -e
[ "$rc" -eq 1 ] || {
  printf 'expected --migrate with no config to exit 1, got %s\n' "$rc" >&2
  cat "$EMPTY/out" >&2
  exit 1
}

printf 'combined dev-task+learn init and legacy migration: PASS\n'
