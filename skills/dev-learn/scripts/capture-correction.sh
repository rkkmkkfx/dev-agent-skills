#!/usr/bin/env bash
# Append one secret-free correction event to the active repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=memory-lib.sh
source "$SCRIPT_DIR/memory-lib.sh"

usage() {
  printf 'Usage: %s --kind KIND --summary TEXT --trigger TEXT --evidence TEXT\n' "${0##*/}" >&2
}

kind=''
summary=''
trigger=''
evidence=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --kind|--summary|--trigger|--evidence)
      [ "$#" -ge 2 ] || { usage; exit 2; }
      case "$1" in
        --kind) kind="$2" ;;
        --summary) summary="$2" ;;
        --trigger) trigger="$2" ;;
        --evidence) evidence="$2" ;;
      esac
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

[ -n "$kind" ] && [ -n "$summary" ] && [ -n "$trigger" ] && [ -n "$evidence" ] || {
  usage
  exit 2
}

# A rejected payload is deliberately a successful no-op: callers can capture
# corrections without branching on potentially sensitive input.
memory_secret_free "$kind" "$summary" "$trigger" "$evidence" || exit 0

agent="$(memory_agent_dir)" || exit 1
repo="$(memory_repo_id)" || exit 1
mkdir -p "$agent" || exit 1

created="$(date -u +%FT%TZ)"
event_id="corr-$(date -u +%Y%m%d%H%M%S)-$$"
line="$(printf '{\"id\":\"%s\",\"repo\":\"%s\",\"created\":\"%s\",\"kind\":\"%s\",\"summary\":\"%s\",\"trigger\":\"%s\",\"evidence\":\"%s\",\"status\":\"candidate\",\"confidence\":\"%s\",\"secret_checked\":true}' \
  "$(memory_json_escape "$event_id")" \
  "$(memory_json_escape "$repo")" \
  "$(memory_json_escape "$created")" \
  "$(memory_json_escape "$kind")" \
  "$(memory_json_escape "$summary")" \
  "$(memory_json_escape "$trigger")" \
  "$(memory_json_escape "$evidence")" \
  "$( [ "$kind" = 'explicit_correction' ] && printf explicit || printf inferred )")"

fingerprint="$(printf '%s\t%s\t%s\t%s' "$kind" "$summary" "$trigger" "$evidence" | cksum | awk '{print $1}')"
if [ -f "$agent/corrections.jsonl" ] && grep -F '"fingerprint":"'"$fingerprint"'"' "$agent/corrections.jsonl" >/dev/null 2>&1; then
  exit 0
fi
line="${line%}}\",\"fingerprint\":\"$fingerprint\"}"
printf '%s\n' "$line" >> "$agent/corrections.jsonl"
