#!/usr/bin/env bash
set -euo pipefail

explicit="${1:-}"
prompt="${2:-}"

explicit_lc="$(printf '%s' "$explicit" | tr '[:upper:]' '[:lower:]')"
case "$explicit_lc" in
  bug|fix|defect)
    echo bug
    exit 0
    ;;
  feature|enhancement|improvement)
    echo feature
    exit 0
    ;;
  chore|maintenance|cleanup)
    echo chore
    exit 0
    ;;
  refactor)
    echo refactor
    exit 0
    ;;
  research|investigate|exploration|spike)
    echo research
    exit 0
    ;;
  docs|documentation)
    echo docs
    exit 0
    ;;
  test|testing|tests)
    echo test
    exit 0
    ;;
  jira)
    echo jira
    exit 0
    ;;
  hotfix)
    echo hotfix
    exit 0
    ;;
esac

prompt_lc="$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]')"

if [[ "$prompt_lc" =~ (^|[^[:alnum:]_])urgent([^[:alnum:]_]|$) ]] ||
   [[ "$prompt_lc" =~ (^|[^[:alnum:]_])production[[:space:]]+outage([^[:alnum:]_]|$) ]] ||
   [[ "$prompt_lc" =~ (^|[^[:alnum:]_])security[[:space:]]+patch([^[:alnum:]_]|$) ]]; then
  echo hotfix
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(failure|regression|error|broken)([^[:alnum:]_]|$) ]]; then
  echo bug
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(add|support|introduce)([^[:alnum:]_]|$) ]]; then
  echo feature
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(rename|reorganize|simplify)([^[:alnum:]_]|$) ]]; then
  echo refactor
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(document|readme|guide)([^[:alnum:]_]|$) ]]; then
  echo docs
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(test|coverage|assertion)([^[:alnum:]_]|$) ]]; then
  echo test
elif [[ "$prompt_lc" =~ (^|[^[:alnum:]_])(investigate|evaluate|compare)([^[:alnum:]_]|$) ]]; then
  echo research
else
  echo chore
fi
