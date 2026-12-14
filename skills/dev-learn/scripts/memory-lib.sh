#!/usr/bin/env bash
# Shared primitives for project-local dev-learn continuity artifacts.
# Source this file from a Git worktree; all paths resolve from that repository.

memory_repo_root() {
  git rev-parse --show-toplevel 2>/dev/null
}

memory_agent_dir() {
  local root
  root="$(memory_repo_root)" || return 1
  printf '%s/.agent\n' "$root"
}

memory_repo_id() {
  local root remote
  root="$(memory_repo_root)" || return 1
  remote="$(git config --get remote.origin.url 2>/dev/null || true)"

  if [ -n "$remote" ]; then
    # A remote is portable across clones. Remove URL credentials before it can
    # become part of a project artifact.
    remote="$(printf '%s' "$remote" | sed -E 's#^([A-Za-z][A-Za-z0-9+.-]*://)[^/@]*@#\1#')"
    printf 'remote:%s\n' "$remote"
  else
    # Local-only repositories have no portable identity; retain a stable path
    # identity rather than inventing an unreliable hash from mutable history.
    printf 'path:%s\n' "$root"
  fi
}

memory_secret_free() {
  local payload="$*" secret_pattern
  secret_pattern='(-----BEGIN[[:space:]][A-Z[:space:]]*PRIVATE[[:space:]]+KEY-----|ghp_[[:alnum:]_]+|github_pat_[[:alnum:]_]+|sk-[[:alnum:]_-]+|AKIA[[:alnum:]]{16}|bearer[[:space:]]+|--(token|password|secret|api[-_]?key)(=|[[:space:]])|(^|[^[:alnum:]_])(api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret|token|secret|password|passwd|cookie)[[:space:]]*[:=]|\.env([/[:space:]]|$))'

  if shopt -q nocasematch; then
    [[ ! "$payload" =~ $secret_pattern ]]
    return
  fi

  shopt -s nocasematch
  if [[ "$payload" =~ $secret_pattern ]]; then
    shopt -u nocasematch
    return 1
  fi
  shopt -u nocasematch
  return 0
}

memory_json_escape() {
  local value="${1-}"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//$'\n'/\\n}"
  value="${value//$'\r'/\\r}"
  value="${value//$'\t'/\\t}"
  value="${value//$'\b'/\\b}"
  value="${value//$'\f'/\\f}"
  printf '%s' "$value"
}

memory_atomic_replace() {
  local requested="${1-}" root agent target temp target_dir
  [ -n "$requested" ] || return 2

  root="$(memory_repo_root)" || return 1
  agent="$(memory_agent_dir)" || return 1
  case "$requested" in
    ..|../*|*/../*|*/.. ) return 2 ;;
    /*) target="$requested" ;;
    *) target="$root/$requested" ;;
  esac
  case "$target" in
    "$agent"/*) ;;
    *) return 2 ;;
  esac

  target_dir="$(dirname "$target")"
  mkdir -p "$agent" "$target_dir" || return 1
  temp="$(mktemp "$agent/.memory-write.XXXXXX")" || return 1
  if ! cat > "$temp"; then
    rm -f "$temp"
    return 1
  fi
  if ! mv "$temp" "$target"; then
    rm -f "$temp"
    return 1
  fi
}
