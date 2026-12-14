#!/usr/bin/env bash
# dev-agent-skills — interactive configuration.
# Writes <repo>/.agent/config.yml with per-skill settings that the skills read.
#
# Usage:
#   bash scripts/init.sh                 # interactive menu (needs a TTY)
#   bash scripts/init.sh --defaults      # write a placeholder config non-interactively
#   bash scripts/init.sh --show          # print the current config and exit
#   bash scripts/init.sh --validate      # sanity-check the current config and exit
#   bash scripts/init.sh --migrate       # rewrite legacy headers/keys in place
#   bash scripts/init.sh --migrate --purge-old-skills  # also remove leftover jira-plan-sync installs
#   SKILLS=plan,routine PLAN_SITE=... bash scripts/init.sh --env   # non-interactive, env-driven
#
# --env vars: SKILLS=plan,routine  (plan aliases: jira)
#   PLAN_{TRACKER,SITE,CLOUD_ID,OWNER,REPO,WORKSPACE,TEAM,ASSIGNEE_NAME,ASSIGNEE_ID,T_TODO,T_IP,T_DONE,DEDUP,EPICS,AGENDA_DIR}
#   PLAN_ROUTES="glob|PROJECT|EPIC;glob2|PROJECT2"
#   JIRA_* aliases of PLAN_* remain supported
#   ROUTINE_{BRANCHES,MEMORY,ROUNDS,ASK_MERGE,SPEC_GATE,PLAN_REVIEW,REVIEWER_CMD,USE_TRACKER,BRANCH_PATTERN,COMMIT_CONV,PR_TEMPLATE,ATTRIB}
#   ROUTINE_USE_JIRA is a legacy alias of ROUTINE_USE_TRACKER
#   ROUTINE_SUBS="name|path|test|lint|build|typecheck|dev;name2|path2"
#   DEV_LEARN_MEMORY_SOURCES="mempalace,claude-mem,native,codex,supermemory,mem0"  DEV_LEARN_{PUSH,PULL}
#
# Zero deps (bash + coreutils). Section-level merge: reconfiguring one skill
# preserves the other's block. A prior config is backed up to config.yml.bak.
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
AGENT_DIR="$REPO_ROOT/.agent"
CONFIG="$AGENT_DIR/config.yml"

c_bold=$'\033[1m'; c_dim=$'\033[2m'; c_red=$'\033[31m'; c_grn=$'\033[32m'; c_off=$'\033[0m'
say() { printf '%s\n' "$*"; }
sec() { printf '\n%s%s%s\n' "$c_bold" "$*" "$c_off"; }
ask() { local p="$1" d="${2:-}" a=""; if [ -n "$d" ]; then read -r -p "$p [$d]: " a || true; else read -r -p "$p: " a || true; fi; printf '%s' "${a:-$d}"; }
yesno() { local p="$1" d="${2:-y}" a=""; read -r -p "$p ($([ "$d" = y ] && echo Y/n || echo y/N)): " a || true; a="${a:-$d}"; [[ "$a" =~ ^[Yy] ]]; }
ensure_dirs() { mkdir -p "$AGENT_DIR"; }
backup() { [ -f "$CONFIG" ] && cp "$CONFIG" "$CONFIG.bak" && say "${c_dim}backed up existing config → $CONFIG.bak$c_off" || true; }
# extract_block <file> <header:> → prints that top-level block (header line + indented body)
extract_block() { awk -v h="$2" 'BEGIN{f=0} $0==h{f=1;print;next} f&&/^[^[:space:]#]/{f=0} f{print}' "$1" 2>/dev/null; }
# Prefer use_tracker; rename use_jira only when the canonical key is absent.
canonicalize_task_keys() {
  if grep -qE '^[[:space:]]*use_tracker:' <<<"$1"; then
    printf '%s\n' "$1" | sed -E '/^[[:space:]]*use_jira:/d'
  else
    printf '%s\n' "$1" | sed -E 's/^([[:space:]]*)use_jira:/\1use_tracker:/'
  fi
}
# Keep a live agenda path when reconfiguring plan-sync. Env PLAN_AGENDA_DIR/JIRA_AGENDA_DIR still wins.
load_existing_agenda_dir() {
  local block="" dir=""
  if [ -f "$CONFIG" ]; then
    block="$(extract_block "$CONFIG" "dev-plan-sync:")"
    [ -n "$block" ] || block="$(extract_block "$CONFIG" "jira-plan-sync:")"
    dir="$(printf '%s\n' "$block" | awk '/^[[:space:]]*agenda_dir:/{print $2; exit}' | tr -d '"')"
  fi
  if [ -n "$dir" ]; then
    J_AGENDA_DIR="$dir"
    return 0
  fi
  if ls "$REPO_ROOT"/docs/jira/*/agenda.md >/dev/null 2>&1 \
     && ! ls "$REPO_ROOT"/docs/agenda/*/agenda.md >/dev/null 2>&1; then
    J_AGENDA_DIR="docs/jira"
  fi
}

# ---- collected values (defaults) --------------------------------------------
J_ENABLED=false; J_TRACKER="jira"; J_SITE=""; J_CLOUD=""; J_OWNER=""; J_REPO=""; J_WORKSPACE=""; J_TEAM=""
J_NAME=""; J_ACCT=""
J_T_TODO="To Do"; J_T_IP="In Progress"; J_T_DONE="Done"; J_DEDUP="7"; J_EPICS="false"; J_AGENDA_DIR="docs/agenda"
declare -a J_ROUTES=()   # "path|PROJECT|EPIC"

R_ENABLED=false; R_BRANCHES="main master staging production prod release"
R_MEMORY=".agent/memory.md"; R_ROUNDS="3"; R_ASK_MERGE="true"; R_USE_TRACKER=""
R_BRANCH_PATTERN="agent/{subproject}/{type}-{slug}"; R_COMMIT_CONV="conventional"; R_PR_TEMPLATE=""; R_ATTRIB="true"
R_SPEC_GATE="risk"; R_PLAN_REVIEW="never"; R_REVIEWER_CMD=""
declare -a R_SUBS=()     # "name|path|test|lint|build|typecheck|dev"

S_ENABLED=false; S_ACTIVE=true; S_MODE="auto"; S_MIN_COMPLEXITY="medium"
DL_ENABLED=false; DL_STATE=".agent/state.md"; DL_CORRECTIONS=".agent/corrections.jsonl"; DL_SYNC=".agent/memory-sync.jsonl"; DL_LIMIT="20"; DL_SOURCES=""; DL_PUSH="true"; DL_PULL="guarded"   # continuity + external memory bridge

configure_spine() {
  sec "Configure dev-spine"
  S_ENABLED=true
  if yesno 'Enable Spine scoped context?' y; then S_ACTIVE=true; else S_ACTIVE=false; fi
  if [ "$S_ACTIVE" = true ]; then
    S_MODE="$(ask 'Activation (auto|always|manual)' "$S_MODE")"
    case "$S_MODE" in auto|always|manual) ;; *) say "Invalid Spine mode"; return 1;; esac
    if [ "$S_MODE" = auto ]; then
      S_MIN_COMPLEXITY="$(ask 'Minimum complexity (low|medium|high)' "$S_MIN_COMPLEXITY")"
      case "$S_MIN_COMPLEXITY" in low|medium|high) ;; *) say "Invalid complexity"; return 1;; esac
    fi
  fi
}
emit_spine_block() {
  echo "dev-spine:"
  echo "  enabled: $S_ACTIVE"
  echo "  mode: $S_MODE"
  echo "  min_complexity: $S_MIN_COMPLEXITY"
  echo "  persistence: worktree"
}

configure_plan() {
  sec "Configure dev-plan-sync"
  J_ENABLED=true
  load_existing_agenda_dir
  J_TRACKER="$(ask 'Tracker (jira|github|linear)' "$J_TRACKER")"
  case "$J_TRACKER" in
    github)
      J_SITE="$(ask 'GitHub host' "${J_SITE:-github.com}")"
      J_OWNER="$(ask 'Default GitHub owner (optional)' "$J_OWNER")"
      J_REPO="$(ask 'Default GitHub repo (optional)' "$J_REPO")"
      J_NAME="$(ask 'Default assignee login' "$J_NAME")"
      J_ACCT="$(ask 'Default assignee id (optional)' "$J_ACCT")"
      ;;
    linear)
      J_SITE="$(ask 'Linear workspace URL or slug' "$J_SITE")"
      J_WORKSPACE="$(ask 'Linear workspace slug' "${J_WORKSPACE:-$J_SITE}")"
      J_TEAM="$(ask 'Default Linear team key (optional)' "$J_TEAM")"
      J_NAME="$(ask 'Default assignee display name' "$J_NAME")"
      J_ACCT="$(ask 'Default assignee user id (optional)' "$J_ACCT")"
      ;;
    *)
      J_TRACKER="jira"
      J_SITE="$(ask 'Jira site (e.g. your-org.atlassian.net)' "$J_SITE")"
      say "${c_dim}cloudId: getAccessibleAtlassianResources via the Atlassian MCP, or the site URL.$c_off"
      J_CLOUD="$(ask 'cloudId (UUID)' "$J_CLOUD")"
      J_NAME="$(ask 'Default assignee display name' "$J_NAME")"
      J_ACCT="$(ask 'Default assignee accountId' "$J_ACCT")"
      ;;
  esac
  say "${c_dim}Transitions are matched by NAME live per issue; override with a numeric id only if names collide.$c_off"
  J_T_TODO="$(ask 'Status name: To Do' "$J_T_TODO")"
  J_T_IP="$(ask 'Status name: In Progress' "$J_T_IP")"
  J_T_DONE="$(ask 'Status name: Done' "$J_T_DONE")"
  J_DEDUP="$(ask 'Dedup window (days)' "$J_DEDUP")"
  if yesno 'Allow the skill to create Epics / umbrellas?' n; then J_EPICS=true; else J_EPICS=false; fi
  J_AGENDA_DIR="$(ask 'Agenda cache directory' "$J_AGENDA_DIR")"
  sec "Routing rules (path glob → tracker project). Blank path to finish."
  while :; do
    local path proj epic
    path="$(ask '  path glob' '')"; [ -z "$path" ] && break
    proj="$(ask '  project key (Jira key / owner/repo / Linear team, or SKIP)' '')"
    epic="$(ask '  standing umbrella key (optional)' '')"
    J_ROUTES+=("$path|$proj|$epic")
  done
}

configure_routine() {
  sec "Configure dev-task"
  R_ENABLED=true
  R_BRANCHES="$(ask 'Protected branches (space-separated)' "$R_BRANCHES")"
  R_MEMORY="$(ask 'Project memory file' "$R_MEMORY")"
  R_ROUNDS="$(ask 'PR review rounds (Santa-loop max)' "$R_ROUNDS")"
  if yesno 'Ask before merge?' y; then R_ASK_MERGE=true; else R_ASK_MERGE=false; fi
  R_SPEC_GATE="$(ask 'Spec gate — confirm the acceptance contract (risk|always|never)' "$R_SPEC_GATE")"
  R_PLAN_REVIEW="$(ask 'Independent plan review before Build (never|risk|always)' "$R_PLAN_REVIEW")"
  R_REVIEWER_CMD="$(ask 'Reviewer CLI command, receives plan pack on stdin (optional)' "$R_REVIEWER_CMD")"
  if yesno 'Does this project use an issue tracker (Jira/GitHub/Linear)?' "$([ "$J_ENABLED" = true ] && echo y || echo n)"; then R_USE_TRACKER=true; else R_USE_TRACKER=false; fi
  R_BRANCH_PATTERN="$(ask 'Branch name pattern' "$R_BRANCH_PATTERN")"
  R_COMMIT_CONV="$(ask 'Commit convention (conventional|plain)' "$R_COMMIT_CONV")"
  R_PR_TEMPLATE="$(ask 'PR template path (optional)' "$R_PR_TEMPLATE")"
  if yesno 'Include attribution/co-author trailer in commits?' y; then R_ATTRIB=true; else R_ATTRIB=false; fi
  say "${c_dim}Single-package project? Leave the subproject map empty — the skill infers.$c_off"
  sec "Subproject map (tag → path + commands). Blank name to finish."
  while :; do
    local name path t l b tc dev
    name="$(ask '  subproject tag' '')"; [ -z "$name" ] && break
    path="$(ask '  path' '')"
    t="$(ask '  test cmd (optional)' '')"; l="$(ask '  lint cmd (optional)' '')"
    b="$(ask '  build cmd (optional)' '')"; tc="$(ask '  typecheck cmd (optional)' '')"
    dev="$(ask '  dev cmd (optional)' '')"
    R_SUBS+=("$name|$path|$t|$l|$b|$tc|$dev")
  done
}

emit_plan_block() {
  echo "dev-plan-sync:"
  echo "  tracker: ${J_TRACKER:-jira}"
  case "${J_TRACKER:-jira}" in
    github)
      echo "  site: ${J_SITE:-github.com}"
      [ -n "$J_OWNER" ] && echo "  owner: ${J_OWNER}"
      [ -n "$J_REPO" ] && echo "  repo: ${J_REPO}"
      echo "  link_pattern: https://${J_SITE:-github.com}/<owner>/<repo>/issues/<KEY>"
      ;;
    linear)
      echo "  site: ${J_SITE:-<workspace>.linear.app}"
      [ -n "$J_WORKSPACE" ] && echo "  workspace: ${J_WORKSPACE}"
      [ -n "$J_TEAM" ] && echo "  team: ${J_TEAM}"
      echo "  link_pattern: https://linear.app/${J_WORKSPACE:-<workspace>}/issue/<KEY>"
      ;;
    *)
      echo "  site: ${J_SITE:-<your-site>.atlassian.net}"
      echo "  cloud_id: ${J_CLOUD:-<cloudId>}"
      echo "  link_pattern: https://${J_SITE:-<your-site>.atlassian.net}/browse/<KEY>"
      ;;
  esac
  echo "  assignee:"
  echo "    name: ${J_NAME:-<name>}"
  echo "    account_id: ${J_ACCT:-<accountId>}"
  echo "  transitions: { todo: \"${J_T_TODO}\", in_progress: \"${J_T_IP}\", done: \"${J_T_DONE}\" }"
  echo "  dedup_window_days: ${J_DEDUP}"
  echo "  create_epics: ${J_EPICS}"
  echo "  agenda_dir: ${J_AGENDA_DIR}"
  echo "  routing:"
  if [ "${#J_ROUTES[@]}" -eq 0 ]; then
    echo "    # - { path: \"projects/**\", project: KEY, epic: KEY-1 }"
  else
    for r in "${J_ROUTES[@]}"; do IFS='|' read -r p pr ep <<<"$r"
      if [ -n "$ep" ]; then echo "    - { path: \"$p\", project: $pr, epic: $ep }"; else echo "    - { path: \"$p\", project: $pr }"; fi
    done
  fi
}

emit_routine_block() {
  echo "dev-task:"
  printf "  protected_branches: ["; local first=1
  for br in $R_BRANCHES; do [ $first = 1 ] && first=0 || printf ", "; printf "%s" "$br"; done; printf "]\n"
  echo "  memory_file: ${R_MEMORY}"
  echo "  review_rounds: ${R_ROUNDS}"
  echo "  ask_before_merge: ${R_ASK_MERGE}"
  echo "  spec_gate: ${R_SPEC_GATE}"
  echo "  plan_review: ${R_PLAN_REVIEW}"
  [ -n "$R_REVIEWER_CMD" ] && echo "  reviewer_cmd: \"${R_REVIEWER_CMD}\""
  echo "  use_tracker: ${R_USE_TRACKER:-$([ "$J_ENABLED" = true ] && echo true || echo false)}"
  echo "  branch_pattern: \"${R_BRANCH_PATTERN}\""
  echo "  commit_convention: ${R_COMMIT_CONV}"
  [ -n "$R_PR_TEMPLATE" ] && echo "  pr_template: ${R_PR_TEMPLATE}"
  echo "  attribution: ${R_ATTRIB}"
  echo "  subprojects:   # optional — omit for a single-package project; the skill infers"
  if [ "${#R_SUBS[@]}" -eq 0 ]; then
    echo "    # web: projects/websites/site"
  else
    for s in "${R_SUBS[@]}"; do IFS='|' read -r n p t l b tc dev <<<"$s"
      if [ -z "$t$l$b$tc$dev" ]; then echo "    $n: $p"; else
        echo "    $n:"; echo "      path: $p"
        [ -n "$t" ]  && echo "      test: \"$t\""
        [ -n "$l" ]  && echo "      lint: \"$l\""
        [ -n "$b" ]  && echo "      build: \"$b\""
        [ -n "$tc" ] && echo "      typecheck: \"$tc\""
        if [ -n "$dev" ]; then echo "      dev: \"$dev\""; fi
      fi
    done
  fi
}

configure_dl() {
  sec "Configure dev-learn (external memory bridge)"
  DL_ENABLED=true
  say "${c_dim}Leave blank to keep dev-learn purely in-repo (no external memory).$c_off"
  DL_SOURCES="$(ask 'Memory sources (comma: mempalace,claude-mem,native,codex,supermemory,mem0)' "$DL_SOURCES")"
  if [ -n "$DL_SOURCES" ]; then
    if yesno 'Push confirmed rules up to the store?' y; then DL_PUSH=true; else DL_PUSH=false; fi
    if yesno 'Allow guarded pull (repo-scoped, secret-filtered, confirm-gated)?' y; then DL_PULL=guarded; else DL_PULL=off; fi
  fi
}

emit_dl_block() {
  echo "dev-learn:"
  echo "  state_file: ${DL_STATE}"
  echo "  corrections_file: ${DL_CORRECTIONS}"
  echo "  sync_file: ${DL_SYNC}"
  echo "  startup_rule_limit: ${DL_LIMIT}"
  printf "  memory_sources: ["; local first=1
  if [ -n "$DL_SOURCES" ]; then
    for src in ${DL_SOURCES//,/ }; do [ $first = 1 ] && first=0 || printf ", "; printf "%s" "$src"; done
  fi
  printf "]\n"
  echo "  push: ${DL_PUSH}"
  echo "  pull: ${DL_PULL}"
}

write_spine_only() {
  ensure_dirs
  local count=0 temp block
  if [ -L "$CONFIG" ]; then say "Refusing to modify symlink config"; return 1; fi
  if [ -f "$CONFIG" ]; then
    count="$(grep -c '^dev-spine:' "$CONFIG" || true)"
    if [ "$count" -gt 1 ]; then say "Duplicate dev-spine blocks; resolve manually"; return 1; fi
  fi
  temp="$(mktemp "$AGENT_DIR/.config-spine.XXXXXX")"
  block="$(emit_spine_block)"
  if [ -f "$CONFIG" ]; then
    if [ "$count" -eq 1 ]; then
      SPINE_BLOCK="$block" awk '
        /^dev-spine:/ { if (!inserted) { print ENVIRON["SPINE_BLOCK"]; inserted=1 }; skip=1; next }
        skip && /^[^[:space:]#]/ {skip=0}
        !skip {print}
      ' "$CONFIG" > "$temp"
    else
      cat "$CONFIG" > "$temp"
      printf '\n%s\n' "$block" >> "$temp"
    fi
  else
    printf 'version: 1\n\n%s\n' "$block" > "$temp"
  fi
  if [ -f "$CONFIG" ] && cmp -s "$CONFIG" "$temp"; then
    rm "$temp"
    say "Spine already configured; no changes"
    return 0
  fi
  backup
  chmod 600 "$temp"
  mv "$temp" "$CONFIG"
  say "updated Spine settings in $CONFIG (other sections preserved)"
}
write_single_section() {
  local name="$1" block="$2" temp count
  ensure_dirs
  if [ -L "$CONFIG" ]; then say "Refusing to modify symlink config"; return 1; fi
  count=0
  if [ -f "$CONFIG" ]; then count="$(grep -c "^$name:" "$CONFIG" || true)"; fi
  if [ "$count" -gt 1 ]; then say "Duplicate $name sections"; return 1; fi
  temp="$(mktemp "$AGENT_DIR/.config-section.XXXXXX")"
  if [ -f "$CONFIG" ]; then
    if [ "$count" -eq 1 ]; then
      SECTION_BLOCK="$block" SECTION_NAME="$name" awk '
        $0 == ENVIRON["SECTION_NAME"] ":" {if (!inserted) {print ENVIRON["SECTION_BLOCK"]; inserted=1}; skip=1; next}
        skip && /^[^[:space:]#]/ {skip=0}
        !skip {print}
      ' "$CONFIG" > "$temp"
    else
      cat "$CONFIG" > "$temp"
      printf '\n%s\n' "$block" >> "$temp"
    fi
  else
    printf 'version: 1\n\n%s\n' "$block" > "$temp"
  fi
  if [ -f "$CONFIG" ] && cmp -s "$CONFIG" "$temp"; then rm "$temp"; return 0; fi
  backup
  chmod 600 "$temp"; mv "$temp" "$CONFIG"
  say "updated $name without rewriting unrelated config"
}
normalize_legacy_config() {
  [ -f "$CONFIG" ] || return 0
  if ! grep -qE '^(jira-plan-sync|routine-developer-task):|^[[:space:]]*use_jira:' "$CONFIG"; then return 0; fi
  if [ -L "$CONFIG" ]; then say "Refusing symlink config"; return 1; fi
  local has_plan=0 has_task=0 has_tracker=0 temp
  grep -q '^dev-plan-sync:' "$CONFIG" && has_plan=1
  grep -q '^dev-task:' "$CONFIG" && has_task=1
  local task_block
  task_block="$(extract_block "$CONFIG" "dev-task:")"
  [ -n "$task_block" ] || task_block="$(extract_block "$CONFIG" "routine-developer-task:")"
  grep -qE '^[[:space:]]*use_tracker:' <<<"$task_block" && has_tracker=1
  temp="$(mktemp "$AGENT_DIR/.config-legacy.XXXXXX")"
  awk -v p="$has_plan" -v t="$has_task" -v u="$has_tracker" '
    /^jira-plan-sync:/ {if (p) {skip=1;next};print "dev-plan-sync:";skip=0;next}
    /^routine-developer-task:/ {if (t) {skip=1;next};print "dev-task:";skip=0;next}
    skip && /^[^[:space:]#]/ {skip=0}
    skip {next}
    /^[[:space:]]*use_jira:/ {if(u) next;sub(/use_jira:/,"use_tracker:")}
    {print}
  ' "$CONFIG" > "$temp"
  if cmp -s "$CONFIG" "$temp"; then rm "$temp"; return 0; fi
  backup
  chmod 600 "$temp"; mv "$temp" "$CONFIG"
}
write_config() {
  # Existing project configurations are edited one section at a time:
  # preserve unknown top-level sections and comments regardless of selected skills.
  if [ -f "$CONFIG" ] && [ ! -L "$CONFIG" ]; then
    normalize_legacy_config
    [ "$J_ENABLED" = false ] || write_single_section dev-plan-sync "$(emit_plan_block)"
    [ "$R_ENABLED" = false ] || write_single_section dev-task "$(emit_routine_block)"
    [ "$DL_ENABLED" = false ] || write_single_section dev-learn "$(emit_dl_block)"
    [ "$S_ENABLED" = false ] || write_spine_only
    return
  fi
  if [ "$J_ENABLED" = true ] && [ "$R_ENABLED" = false ] && [ "$DL_ENABLED" = false ] && [ "$S_ENABLED" = false ]; then
    write_single_section dev-plan-sync "$(emit_plan_block)"; return
  fi
  if [ "$R_ENABLED" = true ] && [ "$J_ENABLED" = false ] && [ "$DL_ENABLED" = false ] && [ "$S_ENABLED" = false ]; then
    write_single_section dev-task "$(emit_routine_block)"; return
  fi
  if [ "$DL_ENABLED" = true ] && [ "$J_ENABLED" = false ] && [ "$R_ENABLED" = false ] && [ "$S_ENABLED" = false ]; then
    write_single_section dev-learn "$(emit_dl_block)"; return
  fi
  if [ "$S_ENABLED" = true ] && [ "$J_ENABLED" = false ] && [ "$R_ENABLED" = false ] && [ "$DL_ENABLED" = false ]; then
    write_spine_only
    return
  fi
  ensure_dirs
  local prev_plan="" prev_routine="" prev_dl="" prev_spine=""
  if [ -f "$CONFIG" ]; then
    prev_plan="$(extract_block "$CONFIG" "dev-plan-sync:")"
    if [ -z "$prev_plan" ]; then
      prev_plan="$(extract_block "$CONFIG" "jira-plan-sync:")"
      prev_plan="${prev_plan/#jira-plan-sync:/dev-plan-sync:}"
    fi
    prev_routine="$(extract_block "$CONFIG" "dev-task:")"
    if [ -z "$prev_routine" ]; then
      prev_routine="$(extract_block "$CONFIG" "routine-developer-task:")"
      prev_routine="${prev_routine/#routine-developer-task:/dev-task:}"
    fi
    [ -n "$prev_routine" ] && prev_routine="$(canonicalize_task_keys "$prev_routine")"
    prev_dl="$(extract_block "$CONFIG" "dev-learn:")"
    prev_spine="$(extract_block "$CONFIG" "dev-spine:")"
  fi
  backup
  {
    echo "# dev-agent-skills configuration. Consumed by the installed skills."
    echo "# Regenerate/validate: bash <dev-init>/scripts/init.sh  (--validate to check)"
    echo "version: 1"
    echo ""
    if [ "$J_ENABLED" = true ]; then emit_plan_block; echo ""
    elif [ -n "$prev_plan" ]; then printf '%s\n\n' "$prev_plan"; fi
    if [ "$R_ENABLED" = true ]; then emit_routine_block; echo ""
    elif [ -n "$prev_routine" ]; then printf '%s\n\n' "$prev_routine"; fi
    if [ "$S_ENABLED" = true ]; then emit_spine_block; echo ""
    elif [ -n "$prev_spine" ]; then printf '%s\n\n' "$prev_spine"; fi
    if [ "$DL_ENABLED" = true ]; then emit_dl_block
    elif [ -n "$prev_dl" ]; then printf '%s\n' "$prev_dl"; fi
  } > "$CONFIG"
  say "wrote ${c_bold}$CONFIG${c_off}"
}

# ---- non-interactive (env) --------------------------------------------------
apply_env() {
  if [ -n "${PLAN_SITE:-}${JIRA_SITE:-}${PLAN_CLOUD_ID:-}${JIRA_CLOUD_ID:-}${PLAN_ROUTES:-}${JIRA_ROUTES:-}${PLAN_TRACKER:-}${JIRA_TRACKER:-}" ] \
     || [[ ",${SKILLS:-}," == *",plan,"* ]] || [[ ",${SKILLS:-}," == *",jira,"* ]]; then
    J_ENABLED=true
    load_existing_agenda_dir
    J_TRACKER="${PLAN_TRACKER:-${JIRA_TRACKER:-$J_TRACKER}}"
    J_SITE="${PLAN_SITE:-${JIRA_SITE:-$J_SITE}}"
    J_CLOUD="${PLAN_CLOUD_ID:-${JIRA_CLOUD_ID:-$J_CLOUD}}"
    J_OWNER="${PLAN_OWNER:-${JIRA_OWNER:-$J_OWNER}}"
    J_REPO="${PLAN_REPO:-${JIRA_REPO:-$J_REPO}}"
    J_WORKSPACE="${PLAN_WORKSPACE:-${JIRA_WORKSPACE:-$J_WORKSPACE}}"
    J_TEAM="${PLAN_TEAM:-${JIRA_TEAM:-$J_TEAM}}"
    J_NAME="${PLAN_ASSIGNEE_NAME:-${JIRA_ASSIGNEE_NAME:-$J_NAME}}"
    J_ACCT="${PLAN_ASSIGNEE_ID:-${JIRA_ASSIGNEE_ID:-$J_ACCT}}"
    J_T_TODO="${PLAN_T_TODO:-${JIRA_T_TODO:-$J_T_TODO}}"
    J_T_IP="${PLAN_T_IP:-${JIRA_T_IP:-$J_T_IP}}"
    J_T_DONE="${PLAN_T_DONE:-${JIRA_T_DONE:-$J_T_DONE}}"
    J_DEDUP="${PLAN_DEDUP:-${JIRA_DEDUP:-$J_DEDUP}}"
    J_EPICS="${PLAN_EPICS:-${JIRA_EPICS:-$J_EPICS}}"
    J_AGENDA_DIR="${PLAN_AGENDA_DIR:-${JIRA_AGENDA_DIR:-$J_AGENDA_DIR}}"
    if [ -n "${PLAN_ROUTES:-}" ]; then IFS=';' read -ra J_ROUTES <<<"$PLAN_ROUTES"
    elif [ -n "${JIRA_ROUTES:-}" ]; then IFS=';' read -ra J_ROUTES <<<"$JIRA_ROUTES"
    fi
  fi
  if [ -n "${ROUTINE_SUBS:-}${ROUTINE_BRANCHES:-}" ] || [[ ",${SKILLS:-}," == *",routine,"* ]]; then
    R_ENABLED=true
    R_BRANCHES="${ROUTINE_BRANCHES:-$R_BRANCHES}"; R_MEMORY="${ROUTINE_MEMORY:-$R_MEMORY}"
    R_ROUNDS="${ROUTINE_ROUNDS:-$R_ROUNDS}"; R_ASK_MERGE="${ROUTINE_ASK_MERGE:-$R_ASK_MERGE}"
    R_USE_TRACKER="${ROUTINE_USE_TRACKER:-${ROUTINE_USE_JIRA:-$R_USE_TRACKER}}"
    R_BRANCH_PATTERN="${ROUTINE_BRANCH_PATTERN:-$R_BRANCH_PATTERN}"
    R_COMMIT_CONV="${ROUTINE_COMMIT_CONV:-$R_COMMIT_CONV}"; R_PR_TEMPLATE="${ROUTINE_PR_TEMPLATE:-$R_PR_TEMPLATE}"; R_ATTRIB="${ROUTINE_ATTRIB:-$R_ATTRIB}"
    R_SPEC_GATE="${ROUTINE_SPEC_GATE:-$R_SPEC_GATE}"; R_PLAN_REVIEW="${ROUTINE_PLAN_REVIEW:-$R_PLAN_REVIEW}"; R_REVIEWER_CMD="${ROUTINE_REVIEWER_CMD:-$R_REVIEWER_CMD}"
    [ -n "${ROUTINE_SUBS:-}" ] && IFS=';' read -ra R_SUBS <<<"$ROUTINE_SUBS"
  fi
  if [[ ",${SKILLS:-}," == *",spine,"* ]] || [ -n "${SPINE_ENABLED:-}${SPINE_MODE:-}${SPINE_MIN_COMPLEXITY:-}" ]; then
    S_ENABLED=true
    S_ACTIVE="${SPINE_ENABLED:-$S_ACTIVE}"
    S_MODE="${SPINE_MODE:-$S_MODE}"
    S_MIN_COMPLEXITY="${SPINE_MIN_COMPLEXITY:-$S_MIN_COMPLEXITY}"
    case "$S_ACTIVE" in true|false) ;; *) say 'SPINE_ENABLED must be true or false'; exit 2;; esac
    case "$S_MODE" in auto|always|manual) ;; *) say 'Invalid SPINE_MODE'; exit 2;; esac
    case "$S_MIN_COMPLEXITY" in low|medium|high) ;; *) say 'Invalid SPINE_MIN_COMPLEXITY'; exit 2;; esac
  fi
  if [ -n "${DEV_LEARN_MEMORY_SOURCES:-}" ] || [[ ",${SKILLS:-}," == *",learn,"* ]]; then
    DL_ENABLED=true
    DL_SOURCES="${DEV_LEARN_MEMORY_SOURCES:-$DL_SOURCES}"
    DL_PUSH="${DEV_LEARN_PUSH:-$DL_PUSH}"; DL_PULL="${DEV_LEARN_PULL:-$DL_PULL}"
  fi
  [ "$J_ENABLED" = true ] || [ "$R_ENABLED" = true ] || [ "$DL_ENABLED" = true ] || [ "$S_ENABLED" = true ] || { say "nothing to configure: set SKILLS= and/or PLAN_*/JIRA_*/ROUTINE_*/DEV_LEARN_* env"; exit 2; }
}

# ---- validate ---------------------------------------------------------------
validate() {
  local errs=0 warns=0
  [ -f "$CONFIG" ] || { say "${c_red}✗ no config at $CONFIG${c_off} — run init"; exit 1; }
  grep -q '^version:' "$CONFIG" || { say "${c_red}✗ missing 'version:'${c_off}"; errs=$((errs+1)); }
  local has_plan=0 has_routine=0
  grep -qE '^(dev-plan-sync|jira-plan-sync):' "$CONFIG" && has_plan=1
  grep -qE '^(dev-task|routine-developer-task):' "$CONFIG" && has_routine=1
  if [ $has_plan = 1 ]; then
    local plan_block tracker
    plan_block="$(extract_block "$CONFIG" "dev-plan-sync:")"
    [ -n "$plan_block" ] || plan_block="$(extract_block "$CONFIG" "jira-plan-sync:")"
    tracker="$(grep -E '^\s*tracker:' <<<"$plan_block" | awk '{print $2}' | tr -d '"' || true)"
    tracker="${tracker:-jira}"
    if [ "$tracker" = jira ]; then
      grep -qE 'cloud_id: *<' <<<"$plan_block" && { say "${c_red}✗ jira cloud_id is a placeholder${c_off}"; errs=$((errs+1)); }
    fi
    grep -qE 'site: *<' <<<"$plan_block" && { say "${c_red}✗ tracker site is a placeholder${c_off}"; errs=$((errs+1)); }
    grep -qE '^\s*routing:\s*$' <<<"$plan_block" && ! grep -qE '^\s*- \{ path:' <<<"$plan_block" && { say "${c_dim}i tracker routing is empty${c_off}"; warns=$((warns+1)); }
  fi
  if grep -qE '^(jira-plan-sync|routine-developer-task):' "$CONFIG" || grep -qE '^[[:space:]]*use_jira:' "$CONFIG"; then
    say "${c_dim}i leftover legacy headers/keys — run: bash <dev-init>/scripts/init.sh --migrate${c_off}"
    warns=$((warns+1))
  fi
  # use_tracker / use_jira consistency
  if [ $has_routine = 1 ]; then
    local task_block
    task_block="$(extract_block "$CONFIG" "dev-task:")"
    [ -n "$task_block" ] || task_block="$(extract_block "$CONFIG" "routine-developer-task:")"
    if grep -qE '^\s*(use_tracker|use_jira): *true' <<<"$task_block" && [ $has_plan = 0 ]; then
      say "${c_red}✗ routine use_tracker/use_jira:true but no dev-plan-sync block${c_off}"; errs=$((errs+1))
    fi
    if grep -qE '^\s*(use_tracker|use_jira): *false' <<<"$task_block" && [ $has_plan = 1 ]; then
      say "${c_dim}i routine use_tracker/use_jira:false while a dev-plan-sync block exists (tracker handoff will be skipped)${c_off}"; warns=$((warns+1))
    fi
  fi
  if grep -q '^dev-spine:' "$CONFIG"; then
    local spine_block
    spine_block="$(extract_block "$CONFIG" "dev-spine:")"
    grep -qE '^  enabled: (true|false)$' <<<"$spine_block" || { say 'Invalid dev-spine enabled'; errs=$((errs+1)); }
    grep -qE '^  mode: (auto|always|manual)$' <<<"$spine_block" || { say 'Invalid dev-spine mode'; errs=$((errs+1)); }
    grep -qE '^  min_complexity: (low|medium|high)$' <<<"$spine_block" || { say 'Invalid dev-spine complexity'; errs=$((errs+1)); }
  fi
  # full schema check if a validator is available
  local schema; schema="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config.schema.json"
  if command -v ajv >/dev/null 2>&1 && command -v yq >/dev/null 2>&1 && [ -f "$schema" ]; then
    yq -o=json "$CONFIG" | ajv validate -s "$schema" -d /dev/stdin >/dev/null 2>&1 \
      && say "${c_grn}✓ schema-valid${c_off}" || { say "${c_red}✗ schema validation failed (ajv)${c_off}"; errs=$((errs+1)); }
  else
    say "${c_dim}(install ajv-cli + yq for full JSON-Schema validation)${c_off}"
  fi
  if [ $errs -gt 0 ]; then say "${c_red}$errs error(s), $warns warning(s)${c_off}"; exit 1; fi
  say "${c_grn}✓ config OK${c_off}${warns:+ ($warns warning(s))}"
}

show_config() { [ -f "$CONFIG" ] && { sec "Current config ($CONFIG)"; cat "$CONFIG"; } || say "No config yet at $CONFIG"; }
write_defaults() { J_ENABLED=true; R_ENABLED=true; write_config; say "${c_dim}Placeholder config written — edit it or re-run interactively.$c_off"; }

legacy_skill_paths() {
  local name="$1"
  printf '%s\n' \
    "${HOME:+$HOME/.claude/skills/$name}" \
    "${HOME:+$HOME/.codex/skills/$name}" \
    "${HOME:+$HOME/.cursor/skills/$name}" \
    "$REPO_ROOT/.claude/skills/$name" \
    "$REPO_ROOT/.codex/skills/$name" \
    "$REPO_ROOT/.cursor/skills/$name" \
    "$REPO_ROOT/.agents/skills/$name"
}

report_legacy_skill_installs() {
  local purge="${1:-0}" found=0 p
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ -e "$p" ] || [ -L "$p" ] || continue
    found=1
    if [ "$purge" = 1 ]; then
      rm -rf "$p"
      say "${c_dim}removed leftover skill install → $p${c_off}"
    else
      say "${c_dim}i leftover skill install: $p${c_off}"
    fi
  done < <(legacy_skill_paths jira-plan-sync)
  if [ "$found" = 1 ]; then
    [ "$purge" = 1 ] || say "${c_dim}re-run with --purge-old-skills to remove leftover jira-plan-sync installs${c_off}"
    say "${c_dim}install the renamed skill: npx skills add <this-repo> --skill dev-plan-sync -g --agent '*' -y${c_off}"
  fi
}

# Rewrite leftover headers/keys in place. Does not move docs/jira or invent settings.
migrate() {
  local purge=0
  [ "${2:-}" = "--purge-old-skills" ] || [ "${MIGRATE_PURGE_SKILLS:-0}" = 1 ] && purge=1
  [ -f "$CONFIG" ] || { say "${c_red}✗ no config at $CONFIG${c_off} — nothing to migrate"; exit 1; }
  local needs=0
  if grep -qE '^(jira-plan-sync|routine-developer-task):' "$CONFIG"; then needs=1; fi
  if grep -qE '^[[:space:]]*use_jira:' "$CONFIG"; then needs=1; fi
  if [ "$needs" = 0 ]; then
    say "${c_grn}✓ config already uses canonical headers${c_off}"
  else
    local plan routine dl spine
    plan="$(extract_block "$CONFIG" "dev-plan-sync:")"
    if [ -z "$plan" ]; then
      plan="$(extract_block "$CONFIG" "jira-plan-sync:")"
      plan="${plan/#jira-plan-sync:/dev-plan-sync:}"
    fi
    routine="$(extract_block "$CONFIG" "dev-task:")"
    if [ -z "$routine" ]; then
      routine="$(extract_block "$CONFIG" "routine-developer-task:")"
      routine="${routine/#routine-developer-task:/dev-task:}"
    fi
    [ -n "$routine" ] && routine="$(canonicalize_task_keys "$routine")"
    dl="$(extract_block "$CONFIG" "dev-learn:")"
    spine="$(extract_block "$CONFIG" "dev-spine:")"
    backup
    {
      echo "# dev-agent-skills configuration. Consumed by the installed skills."
      echo "# Regenerate/validate: bash <dev-init>/scripts/init.sh  (--validate to check)"
      echo "version: 1"
      echo ""
      [ -n "$plan" ] && { printf '%s\n\n' "$plan"; }
      [ -n "$routine" ] && { printf '%s\n\n' "$routine"; }
      [ -n "$spine" ] && { printf '%s\n\n' "$spine"; }
      [ -n "$dl" ] && printf '%s\n' "$dl"
    } > "$CONFIG"
    say "migrated ${c_bold}$CONFIG${c_off} → dev-plan-sync: / use_tracker"
  fi
  report_legacy_skill_installs "$purge"
  validate
}

main_menu() {
  sec "dev-agent-skills · init"; say "Repo: $REPO_ROOT"
  PS3=$'\nSelect: '
  select _ in "Configure dev-plan-sync" "Configure dev-task" "Configure both" "Configure dev-learn (external memory)" "Configure dev-spine" "Show current config" "Validate config" "Migrate legacy config" "Quit"; do
    case "${REPLY:-}" in
      1) configure_plan; write_config; break;;
      2) configure_routine; write_config; break;;
      3) configure_plan; configure_routine; write_config; break;;
      4) configure_dl; write_config; break;;
      5) configure_spine; write_config; break;;
      6) show_config;;
      7) validate || true;;
      8) migrate --migrate;;
      9|q|Q) say "bye"; exit 0;;
      *) say "pick 1-9";;
    esac
  done
}

case "${1:-}" in
  --show)     show_config; exit 0;;
  --validate) validate; exit 0;;
  --migrate)  migrate "$@";;
  --defaults) write_defaults; exit 0;;
  --env)      apply_env; write_config; { [ "$J_ENABLED" = true ] && [ "${PLAN_SCAFFOLD:-${JIRA_SCAFFOLD:-1}}" = 1 ] && mkdir -p "$REPO_ROOT/$J_AGENDA_DIR"; } || true; exit 0;;
  --help|-h)  sed -n '2,22p' "$0"; exit 0;;
  "")         if [ -t 0 ]; then main_menu; else say "No TTY — writing placeholder (use --defaults to silence)."; write_defaults; fi;;
  *)          say "unknown arg: $1 (see --help)"; exit 2;;
esac
 