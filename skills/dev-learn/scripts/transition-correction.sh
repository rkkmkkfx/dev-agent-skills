#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/memory-lib.sh"
id=''; status=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --id) [ "$#" -ge 2 ] || exit 2; id="$2"; shift 2 ;;
    --status) [ "$#" -ge 2 ] || exit 2; status="$2"; shift 2 ;;
    *) exit 2 ;;
  esac
done
case "$status" in candidate|confirmed|superseded|discarded) ;; *) exit 2 ;; esac
[ -n "$id" ] || exit 2
memory_secret_free "$id" "$status" || exit 0
agent="$(memory_agent_dir)" || exit 1
file="$agent/corrections.jsonl"
[ -f "$file" ] || exit 1
grep -F '"id":"'"$id"'"' "$file" >/dev/null || exit 1
created="$(date -u +%FT%TZ)"
printf '{"id":"transition-%s-%s","correction_id":"%s","status":"%s","created":"%s","secret_checked":true}\n' "$(date -u +%Y%m%d%H%M%S)" "$$" "$(memory_json_escape "$id")" "$status" "$created" >> "$file"
