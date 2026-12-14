#!/usr/bin/env bash
# Agenda reconcile helper for the Jira adapter (dev-plan-sync). The Atlassian MCP
# JQL result is large, so save it to a file, then run this to get a compact,
# agenda-ready list without loading the raw JSON into the agent's context.
# GitHub / Linear adapters use their own compact list commands — see SKILL.md.
#
# Usage:
#   agenda-sync.sh <mcp-jql-result.json>
#
# Input JSON shape: { "issues": { "nodes": [ { "key", "fields": { "summary",
#   "status": {"name"}, "issuetype": {"name"}, "parent": {"key"} } } ] } }
# Output (TSV): KEY <tab> STATUS <tab> ISSUETYPE <tab> PARENT <tab> SUMMARY, sorted by key.
set -euo pipefail
f="${1:-}"
[ -n "$f" ] && [ -f "$f" ] || { echo "usage: agenda-sync.sh <mcp-jql-result.json>" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "jq required" >&2; exit 3; }

jq -r '
  (.issues.nodes // .issues // [])[]
  | [ .key,
      (.fields.status.name // "?"),
      (.fields.issuetype.name // "?"),
      (.fields.parent.key // "-"),
      (.fields.summary // "") ]
  | @tsv
' "$f" | sort -t- -k2 -n

echo "" >&2
echo "Reconcile each row against the default branch: a 'To Do' whose work is already merged is stale-done — verify with git, transition to Done, and move its agenda row with commit/PR proof." >&2
