---
name: dev-init
description: Use when a repository needs its dev-agent-skills configuration created, validated, or safely reconfigured.
---

# dev-init

Configure the installed dev-agent-skills for the current repo. Writes `.agent/config.yml` (which the other skills read). Invoke it as `/dev-init` in Claude Code, or by asking an agent to "init / configure dev-agent-skills".

Do not auto-run this skill at the start of a Cursor Cloud session. If `.agent/config.yml` is absent, the other skills use built-in defaults and offer `/dev-init`. `--defaults` writes a placeholder Jira `cloud_id` that fails `--validate`. Never guess tracker project keys.

## Spine setup

The interactive /dev-init menu includes **Configure dev-spine**. Ask whether to enable scoped context; when enabled, ask activation mode (auto, always, manual) and minimum complexity (low, medium, high) for auto. Persist as dev-spine in .agent/config.yml. Noninteractive: SKILLS=spine SPINE_ENABLED=true SPINE_MODE=auto SPINE_MIN_COMPLEXITY=medium bash scripts/init.sh --env. Reconfiguration of other skills must preserve existing Spine config. This is configuration only; no native model history interception.

## What to do when invoked

`dev-init` is a deterministic configuration phase. Discover and collect settings first, then delegate serialization and validation to `scripts/init.sh`; do not hand-edit YAML from model output. Keep discovery notes separate from the final config artifact and show only the resulting config plus validation status.

1. **Locate the repo:** `git rev-parse --show-toplevel`. The config target is `<repo>/.agent/config.yml`.
2. **Show current state:** if `.agent/config.yml` already exists, run `bash <this-skill>/scripts/init.sh --show` and offer: reconfigure, migrate leftover headers (`--migrate`), or stop. If the file still has `jira-plan-sync:`, `routine-developer-task:`, or `use_jira`, run `--migrate` first (optional `--purge-old-skills` removes leftover `jira-plan-sync` installs).
3. **Present the menu — interactively, in the host's native UI:**
   - **Claude Code:** `AskUserQuestion`.
   - **Cursor:** `AskQuestion` when the host attached it (not every model — if the tool is absent, lettered options in chat).
   - **Codex:** `request_user_input` when available (Plan mode; Default mode needs `default_mode_request_user_input` / current Codex). If a Default-mode card auto-resolves empty, that is not a confirmation — ask again in chat or run the terminal menu.
   - **No structured tool:** ask the questions in turn, or fall back to `bash <this-skill>/scripts/init.sh`.

   First question: which skill(s) to configure — `dev-plan-sync` / `dev-task` / both / `dev-learn`. Then collect that skill's settings (below), prefilling sensible defaults and any values you can discover (e.g. Jira cloudId via `getAccessibleAtlassianResources`, GitHub `gh auth status`, Linear teams via the Linear MCP).
4. **Write the config non-interactively** by running the bundled script with env vars:
   ```bash
   SKILLS=plan,routine \
   PLAN_TRACKER=jira PLAN_SITE=... PLAN_CLOUD_ID=... PLAN_ASSIGNEE_NAME=... PLAN_ASSIGNEE_ID=... \
   PLAN_ROUTES="glob|PROJECT|EPIC;glob2|PROJECT2" \
   ROUTINE_SUBS="name|path|test;name2|path2" \
   bash <this-skill>/scripts/init.sh --env
   ```
   (Omit a skill from `SKILLS` and its block is skipped. Transitions/dedup/etc. default if unset — see `config.example.yml`.)
5. **Confirm:** print the resulting `.agent/config.yml` (`--show`) so the user sees what was written. The script backs up any prior config to `.agent/config.yml.bak`.

### Auto-discovery (prefer over asking)

Before prompting, discover what you can so the menu just needs confirmation:
- **Jira cloudId** → `getAccessibleAtlassianResources`; **projects** → `getVisibleJiraProjects`.
- **GitHub** → `gh auth status` + `gh repo view`; **Linear** → list teams via the Linear MCP.
- **Transition names** → resolve live per issue/team; store the **names** (`To Do` / `In Progress` / `Done`), not ids.
- **Subproject commands** → read the repo's `package.json`/workspace/Makefile to suggest `test`/`lint`/`build`/`typecheck`/`dev`.

## Settings collected

**dev-plan-sync** — `SKILLS` includes `plan` (`jira` is a legacy alias):
- `PLAN_TRACKER` (jira|github|linear, default jira), `PLAN_SITE`, `PLAN_CLOUD_ID` (Jira), `PLAN_OWNER`/`PLAN_REPO` (GitHub), `PLAN_WORKSPACE`/`PLAN_TEAM` (Linear), `PLAN_ASSIGNEE_NAME`, `PLAN_ASSIGNEE_ID`
- `PLAN_T_TODO` / `PLAN_T_IP` / `PLAN_T_DONE` — status **names** (default `To Do` / `In Progress` / `Done`); `PLAN_DEDUP` (7), `PLAN_EPICS` (false), `PLAN_AGENDA_DIR` (existing `agenda_dir` if set, else `docs/jira` when that cache exists, else `docs/agenda`)
- `PLAN_ROUTES` — `;`-joined `glob|PROJECT|EPIC` (EPIC optional; `project: SKIP` to exclude a path)
- `JIRA_*` env names remain supported as aliases of `PLAN_*`

**dev-task** — `SKILLS` includes `routine`:

Use `dev-task:` for new configuration. Existing `routine-developer-task:` blocks remain readable as a fallback when `dev-task:` is absent; never merge both blocks. The init script migrates the legacy header when preserving an existing task block. The `SKILLS=routine` selector and `ROUTINE_*` environment variables remain supported.
- `ROUTINE_BRANCHES` (default protected set), `ROUTINE_MEMORY` (.agent/memory.md), `ROUTINE_ROUNDS` (3), `ROUTINE_ASK_MERGE` (true), `ROUTINE_USE_TRACKER` (`ROUTINE_USE_JIRA` is a legacy alias)
- `ROUTINE_SPEC_GATE` (`risk|always|never`, default `risk` — acceptance-contract confirmation), `ROUTINE_PLAN_REVIEW` (`never|risk|always`, default `never` — independent plan review), `ROUTINE_REVIEWER_CMD` (external AI CLI reviewer; receives the plan pack on stdin, prints `CONVERGED` or `REVISE`)
- `ROUTINE_BRANCH_PATTERN` (`agent/{subproject}/{type}-{slug}`), `ROUTINE_COMMIT_CONV` (conventional), `ROUTINE_PR_TEMPLATE`, `ROUTINE_ATTRIB` (true)
- `ROUTINE_SUBS` — `;`-joined `name|path|test|lint|build|typecheck|dev` (all after path optional)

**dev-learn** — `SKILLS` includes `learn`:
- `DEV_LEARN_MEMORY_SOURCES` (comma: `mempalace,claude-mem,native,codex,supermemory,mem0`; empty = pure in-repo), `DEV_LEARN_PUSH` (true), `DEV_LEARN_PULL` (`guarded`|`off`)

## Direct invocations (no agent)

```bash
bash <this-skill>/scripts/init.sh            # terminal menu (needs a TTY)
bash <this-skill>/scripts/init.sh --show     # print current config
bash <this-skill>/scripts/init.sh --validate # sanity-check the config
bash <this-skill>/scripts/init.sh --migrate  # rewrite jira-plan-sync: / use_jira / routine-developer-task:
bash <this-skill>/scripts/init.sh --migrate --purge-old-skills
bash <this-skill>/scripts/init.sh --defaults # placeholder config to hand-edit
bash <this-skill>/scripts/init.sh --help
```

After writing, run `--validate` and show the result. Full schema: `config.example.yml` + `config.schema.json` (in this skill dir).
