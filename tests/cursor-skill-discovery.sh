#!/usr/bin/env bash
# Cursor Cloud discovers .agents/skills/, not the plugin layout at skills/.
# Committed aliases must resolve to the canonical SKILL.md, stay relative,
# and the installer must never write .agent/config.yml.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/skills"
AGENTS="$ROOT/.agents/skills"
INSTALL="$ROOT/scripts/install-cursor-skills.sh"

fails=0
fail() { printf '  FAIL %s\n' "$*" >&2; fails=$((fails + 1)); }
ok() { printf '  ok   %s\n' "$*"; }

found=0
for skill_md in "$SRC"/*/SKILL.md; do
  [ -f "$skill_md" ] || continue
  found=1
  name="$(basename "$(dirname "$skill_md")")"
  dest="$AGENTS/$name"
  if [ ! -L "$dest" ]; then
    fail "$name: .agents/skills/$name is not a symlink"
    continue
  fi
  target="$(readlink "$dest")"
  case "$target" in
    /*) fail "$name: symlink is absolute ($target); must be relative" ;;
    ../../skills/"$name") ok "$name relative alias" ;;
    *) fail "$name: unexpected symlink target [$target]" ;;
  esac
  if [ ! -f "$dest/SKILL.md" ]; then
    fail "$name: alias does not resolve to SKILL.md"
  else
    canonical="$(cd "$(dirname "$skill_md")" && pwd -P)"
    resolved="$(cd "$dest" && pwd -P)"
    if [ "$canonical" != "$resolved" ]; then
      fail "$name: alias resolves to $resolved, expected $canonical"
    else
      ok "$name resolves to skills/$name"
    fi
  fi
done

if [ "$found" -eq 0 ]; then
  fail "no skills/*/SKILL.md found"
fi

# Extra aliases with no matching skills/ tree would drift.
if [ -d "$AGENTS" ]; then
  for dest in "$AGENTS"/*; do
    [ -e "$dest" ] || [ -L "$dest" ] || continue
    [ -d "$dest" ] || [ -L "$dest" ] || continue
    name="$(basename "$dest")"
    [ -f "$SRC/$name/SKILL.md" ] || fail "orphan alias .agents/skills/$name (no skills/$name/SKILL.md)"
  done
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cursor-skill-discovery.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# Installer must be idempotent, must not write repo config, and may link HOME.
had_config=0
[ -e "$ROOT/.agent/config.yml" ] && had_config=1
before="$(git -C "$ROOT" status --porcelain -- .agents/skills)"
HOME="$TMP" INSTALL_CURSOR_HOME_SKILLS=1 bash "$INSTALL"
after="$(git -C "$ROOT" status --porcelain -- .agents/skills)"
if [ "$before" != "$after" ]; then
  fail "installer dirtied .agents/skills (not idempotent against committed aliases)"
else
  ok "installer is idempotent against committed aliases"
fi

if [ "$had_config" -eq 0 ] && [ -e "$ROOT/.agent/config.yml" ]; then
  fail "installer wrote .agent/config.yml"
else
  ok "installer did not write .agent/config.yml"
fi

for skill_md in "$SRC"/*/SKILL.md; do
  [ -f "$skill_md" ] || continue
  name="$(basename "$(dirname "$skill_md")")"
  home_link="$TMP/.cursor/skills/$name"
  if [ ! -L "$home_link" ]; then
    fail "HOME link missing for $name"
    continue
  fi
  if [ ! -f "$home_link/SKILL.md" ]; then
    fail "HOME link for $name does not resolve to SKILL.md"
  else
    ok "HOME link $name"
  fi
done

if [ -e "$TMP/.agent/config.yml" ]; then
  fail "installer wrote $TMP/.agent/config.yml"
fi

# Contract sentences that would silently invert the should/can split.
if grep -F -q 'Do **not** auto-run `/dev-init` at session start' "$ROOT/README.md"; then
  ok "README forbids silent /dev-init"
else
  fail "README lost the silent-/dev-init prohibition"
fi
if grep -F -q 'Do not auto-run this skill at the start of a Cursor Cloud session' "$ROOT/skills/dev-init/SKILL.md"; then
  ok "dev-init forbids Cloud boot"
else
  fail "dev-init SKILL.md lost the Cloud-boot prohibition"
fi

echo ""
if [ "$fails" -eq 0 ]; then
  printf 'cursor-skill-discovery: PASS\n'
  exit 0
fi
printf 'cursor-skill-discovery: %s FAIL\n' "$fails"
exit 1
