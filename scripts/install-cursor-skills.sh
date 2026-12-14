#!/usr/bin/env bash
# Expose this repo's skills/ tree to Cursor discovery paths.
#
# Canonical SKILL.md files stay under skills/ (vercel-labs/skills + plugin
# marketplace). Cursor Cloud does not scan skills/. This script links each
# skill into:
#   .agents/skills/<name>  → ../../skills/<name>   (committed, JIT clones)
#   ~/.cursor/skills/<name> → <abs>/skills/<name>  (optional Cloud VM home)
#
# Does not run /dev-init. Does not write .agent/config.yml.
#
# Idempotent. Safe as a Cursor environment `install` command. Set
# INSTALL_CURSOR_HOME_SKILLS=0 to skip the home-directory links (CI).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/skills"
AGENTS_DIR="$ROOT/.agents/skills"
HOME_SKILLS="${CURSOR_SKILLS_HOME:-${HOME:+$HOME/.cursor/skills}}"

link_repo() {
  local name="$1"
  local dest="$AGENTS_DIR/$name"
  local target="../../skills/$name"
  mkdir -p "$AGENTS_DIR"
  if [ -L "$dest" ]; then
    if [ "$(readlink "$dest")" = "$target" ]; then
      return 0
    fi
  elif [ -e "$dest" ]; then
    printf 'install-cursor-skills: refusing to replace non-symlink %s\n' "$dest" >&2
    return 1
  fi
  ln -sfn "$target" "$dest"
}

link_home() {
  local name="$1"
  [ -n "$HOME_SKILLS" ] || return 0
  mkdir -p "$HOME_SKILLS"
  ln -sfn "$SRC/$name" "$HOME_SKILLS/$name"
}

found=0
for skill_md in "$SRC"/*/SKILL.md; do
  [ -f "$skill_md" ] || continue
  found=1
  name="$(basename "$(dirname "$skill_md")")"
  link_repo "$name"
  if [ "${INSTALL_CURSOR_HOME_SKILLS:-1}" != "0" ]; then
    link_home "$name"
  fi
done

if [ "$found" -eq 0 ]; then
  printf 'install-cursor-skills: no skills/*/SKILL.md under %s\n' "$SRC" >&2
  exit 1
fi
