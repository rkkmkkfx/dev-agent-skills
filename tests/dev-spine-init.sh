#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q
mkdir -p .agent
cat > .agent/config.yml <<'YAML'
version: 1

dev-task:
  use_tracker: false
YAML
SKILLS=spine SPINE_ENABLED=true SPINE_MODE=auto SPINE_MIN_COMPLEXITY=high bash "$ROOT/skills/dev-init/scripts/init.sh" --env
grep -qx '  enabled: true' .agent/config.yml
grep -qx '  mode: auto' .agent/config.yml
grep -qx '  min_complexity: high' .agent/config.yml
grep -qx '  persistence: worktree' .agent/config.yml
grep -qx '  use_tracker: false' .agent/config.yml
bash "$ROOT/skills/dev-init/scripts/init.sh" --validate
SKILLS=spine SPINE_ENABLED=false SPINE_MODE=manual bash "$ROOT/skills/dev-init/scripts/init.sh" --env
grep -qx '  enabled: false' .agent/config.yml
grep -qx '  mode: manual' .agent/config.yml
[ "$(grep -c '^dev-spine:' .agent/config.yml)" -eq 1 ]
if SKILLS=spine SPINE_MODE=invalid bash "$ROOT/skills/dev-init/scripts/init.sh" --env; then
  echo "invalid mode accepted" >&2; exit 1
fi
# Existing custom sections and comments must survive an opt-in Spine setup byte-for-byte.
cat > .agent/config.yml <<'YAML'
# Preserved header
version: 1
custom-local-tool:
  command: "quoted: yes"
  nested:
    - one
    - two

dev-task:
  use_tracker: false # preserve comment
YAML
cp .agent/config.yml before.yml
SKILLS=spine SPINE_ENABLED=true SPINE_MODE=auto bash "$ROOT/skills/dev-init/scripts/init.sh" --env
grep -Fqx '# Preserved header' .agent/config.yml
grep -Fqx 'custom-local-tool:' .agent/config.yml
grep -Fqx '  command: "quoted: yes"' .agent/config.yml
grep -Fqx '  use_tracker: false # preserve comment' .agent/config.yml
cp .agent/config.yml configured.yml
SKILLS=spine SPINE_ENABLED=true SPINE_MODE=auto bash "$ROOT/skills/dev-init/scripts/init.sh" --env
cmp configured.yml .agent/config.yml
SKILLS=spine SPINE_ENABLED=false SPINE_MODE=manual bash "$ROOT/skills/dev-init/scripts/init.sh" --env
grep -Fqx 'custom-local-tool:' .agent/config.yml
[ "$(grep -c '^dev-spine:' .agent/config.yml)" -eq 1 ]
# Prevent accidentally overwriting a second duplicate section.
printf '\ndev-spine:\n  enabled: false\n' >> .agent/config.yml
cp .agent/config.yml duplicate.yml
if SKILLS=spine bash "$ROOT/skills/dev-init/scripts/init.sh" --env; then echo 'duplicate accepted' >&2; exit 1; fi
cmp duplicate.yml .agent/config.yml
# Reconfiguring other skills must also preserve unrelated sections.
cat > .agent/config.yml <<'YAML'
version: 1
custom-feature:
  enabled: true # must survive
dev-task:
  use_tracker: false
dev-spine:
  enabled: true
  mode: manual
  min_complexity: high
  persistence: worktree
YAML
SKILLS=routine ROUTINE_USE_TRACKER=false bash "$ROOT/skills/dev-init/scripts/init.sh" --env
grep -Fqx 'custom-feature:' .agent/config.yml
grep -Fqx '  enabled: true # must survive' .agent/config.yml
grep -Fqx '  mode: manual' .agent/config.yml
[ "$(grep -c '^dev-spine:' .agent/config.yml)" -eq 1 ]
echo 'dev-spine init config smoke tests: PASS'
