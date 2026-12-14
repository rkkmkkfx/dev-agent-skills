#!/usr/bin/env bash
# Pins the prose contracts that would silently drift if an editor "simplified"
# a skill. The 2026-09-08 spec claimed the pipeline line was byte-identical
# across README / SKILL.md / AGENTS.md; this is the test that was not written.
# The 2026-09-14 loop/graph discipline adds four more phrases that must stay
# in the skill that owns them. The 2026-09-14 prompt-enhancement decision
# pins that Phase 0 copies named constraints and does not rewrite the request.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PIPELINE='Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown'

fails=0
check() { # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then printf '  ok   %s\n' "$1"
  else printf '  FAIL %s: expected [%s], got [%s]\n' "$1" "$2" "$3"; fails=$((fails+1)); fi
}

extract_pipeline() {
  # The fenced pipeline line is unique in each of these files.
  grep -F -m1 "$PIPELINE" "$1" >/dev/null
}

count_phrase() {
  grep -F -c -- "$2" "$1" || true
}

readme="$ROOT/README.md"
task_skill="$ROOT/skills/dev-task/SKILL.md"
task_agents="$ROOT/skills/dev-task/AGENTS.md"
learn_skill="$ROOT/skills/dev-learn/SKILL.md"
week_skill="$ROOT/skills/dev-week-plan/SKILL.md"

check "README has pipeline"     0 "$(extract_pipeline "$readme"; echo $?)"
check "SKILL.md has pipeline"   0 "$(extract_pipeline "$task_skill"; echo $?)"
check "AGENTS.md has pipeline"  0 "$(extract_pipeline "$task_agents"; echo $?)"

# Isolated Roast — the anti-convergence rule.
check "Roast isolation in SKILL"  1 "$(count_phrase "$task_skill" "do not let the second persona read the first's findings")"
check "Roast isolation in AGENTS" 1 "$(count_phrase "$task_agents" "do not let the second persona read the first's findings")"

# Unit return — the anti-batch-rewrite rule.
check "unit-return in SKILL"   1 "$(count_phrase "$task_skill" "Return the unit, not the batch.")"
check "unit-return in AGENTS"  1 "$(count_phrase "$task_agents" "A red check returns as a unit")"

# Splitter landing — the learning edge.
check "Lands in in learn skill" 1 "$(test "$(count_phrase "$learn_skill" "Lands in: splitter | worker")" -ge 1 && echo 1 || echo 0)"
check "splitter consumer in week-plan" 1 "$(test "$(count_phrase "$week_skill" "Lands in: splitter")" -ge 1 && echo 1 || echo 0)"

# Blast-radius gating — closed irreversible lane.
check "blast-radius gate in SKILL"  1 "$(count_phrase "$task_skill" "Gate on blast radius, not confidence.")"
check "closed lane in SKILL"        1 "$(test "$(count_phrase "$task_skill" "This lane does not open")" -ge 1 && echo 1 || echo 0)"
check "blast-radius in AGENTS"      1 "$(test "$(count_phrase "$task_agents" "Gate on blast radius, not confidence")" -ge 1 && echo 1 || echo 0)"
# Deploy-gating CI is closed, not confirm-then-proceed (blanket "changing CI/CD" inverted the lane).
check "SKILL.md no blanket CI confirm"  0 "$(count_phrase "$task_skill" "changing CI/CD")"
check "AGENTS.md no blanket CI confirm" 0 "$(count_phrase "$task_agents" "changing CI/CD")"
check "SKILL.md closed names gating CI" 1 "$(test "$(count_phrase "$task_skill" "CI that gates deploys")" -ge 2 && echo 1 || echo 0)"
check "AGENTS.md closed names gating CI" 1 "$(test "$(count_phrase "$task_agents" "CI that gates deploys")" -ge 1 && echo 1 || echo 0)"

# Phase 0 does not LLM-rewrite the originator's prompt (Enhance is not a phase).
check "no rewrite raw request in SKILL"  1 "$(count_phrase "$task_skill" "Do not rewrite the raw request.")"
check "no rewrite raw request in AGENTS" 1 "$(count_phrase "$task_agents" "Do not rewrite the raw request.")"

# UserPromptSubmit is a reminder, not a rewrite, and stays wired in the plugin hook file.
hook_json="$ROOT/hooks/hooks.json"
submit_script="$ROOT/skills/dev-task/scripts/on-prompt-submit.sh"
check "UserPromptSubmit in hooks.json" 1 "$(test "$(count_phrase "$hook_json" "UserPromptSubmit")" -ge 1 && echo 1 || echo 0)"
check "submit hook does not rewrite"  1 "$(count_phrase "$submit_script" "Do not rewrite the raw request.")"
check "README names tagged-skill hook" 1 "$(test "$(count_phrase "$readme" "Never-skip tagged skill")" -ge 1 && echo 1 || echo 0)"

echo ""
if [ "$fails" -eq 0 ]; then printf 'prose-contract regressions: PASS\n'; exit 0
else printf 'prose-contract regressions: %s FAIL\n' "$fails"; exit 1; fi
