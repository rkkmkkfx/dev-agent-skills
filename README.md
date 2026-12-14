# Dev Agent Skills

Reusable skills for Claude Code, Codex, Cursor, and other coding agents.

This repository uses the `vercel-labs/skills` layout:

```txt
skills/                 canonical SKILL.md (plugin + npx skills)
  dev-intent/
    SKILL.md
    scripts/new-intent.sh
    templates/intent.md
  dev-task/
    SKILL.md
  dev-plan-sync/
    SKILL.md
  dev-init/
    SKILL.md
    scripts/init.sh
    config.example.yml
    config.schema.json
  dev-doctor/
    SKILL.md
    scripts/doctor.sh
  dev-learn/
    SKILL.md
    scripts/capture.sh
  dev-week-plan/
    SKILL.md
    scripts/week-scan.sh
    templates/
.agents/skills/         relative aliases of skills/ for Cursor (incl. Cloud)
```

## Agentic Engineering workflow

The primary workflow separates reasoning from deterministic execution:

```txt
Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown
```

The raw request is not rewritten before Scout. Named files, functions, or signatures already in the prompt are copied onto the task card; inventing the rest is Scout and Roast.

`dev-task` runs task work inside an isolated Git worktree at `.worktrees/<task-id>`. Each phase writes a compact handoff under `.agent/handoffs/<task-id>/` and the next phase consumes only that handoff plus targeted repository evidence. Hosts that support context reset should start each phase fresh; otherwise agents must simulate the boundary by discarding prior phase text.

The pipeline ends at **Teardown**, which is mandatory and runs even for abandoned tasks: every uncommitted change in the worktree is committed, deliberately discarded, or parked on a pushed branch with a note and a ticket, and only then is the worktree removed. Without it a repository accrues abandoned worktrees, and work recorded as "complete but uncommitted" quietly ceases to exist. Tasks that genuinely cannot run in a worktree — the service under test runs from the main checkout, the change has no branch representation at all (DNS, edge config), or the task *is* worktree maintenance — are declared **main-checkout tasks** and keep every other guarantee, protected-branch safety included.

Before planning or tracker synchronization, the Roast Council stress-tests the request through three personas:

- **The Contrarian** — failure modes, edge cases, single points of failure, and over-engineering.
- **The First-Principles Thinker** — the smallest outcome and 80% of the scope to remove.
- **The Maintainer** — readability, ownership, testing burden, and future technical debt.

The council must emit exactly one verdict: `[GREEN LIGHT | RESHAPE | KILL]`. `KILL` stops the task; `RESHAPE` requires a revised task and another verdict.

After a `GREEN LIGHT`, the **Spec** phase turns the request into an acceptance contract (`.agent/handoffs/<task-id>/spec.md`): observable criteria, each tagged with a verify route — `command`, `artifact`, or `user`. When `spec_gate` gates the task (default: non-low-risk tasks), the user confirms the contract before planning. Every plan step must map to a criterion; a criterion with no step is a silent requirements change and returns to Spec instead of shrinking the contract. An optional convergence gate (`plan_review` + `reviewer_cmd`) gives the plan an independent review before Build.

Verification is delegated to configured local CLI commands or bundled scripts. Exit codes are authoritative: clean runs contribute no logs, while failures expose only filtered `stderr`. Required checks are fixed and rerun until they pass or the task blocks after three failed attempts. Independent checks may run in parallel, and a separate evaluator can assess acceptance criteria from compact artifacts rather than trusting the builder's claim. On top of the deterministic checks, the **UAT walk** records PASS/FAIL with evidence for every contract criterion before the PR is created.

A loop lives inside a phase: produce, check, correct until a program can evaluate green. The graph lives between phases and between lanes. Roast personas run isolated so they do not echo each other; a red check returns as one unit so green work is not rewritten; a confirmed cause is tagged `Lands in: splitter` when it should reshape the next cut, not only the next worker. Gate on blast radius, not confidence. A verdict that does not change what runs next is a report. Any failure you do not turn into a constraint, you will meet again.

Native stacked PRs are an option for dependent changes needing separate reviews. Each layer inherits trunk CI. `dev-task` documents per-PR cancellation and conditional expensive jobs, with safeguards for independently mergeable layers and merge queues; stacks alone do not reduce Actions usage.

Related subtasks of one complex request in one repository default to **one delivery branch and one PR**, with local verification per subtask and combined review before delivery. When separate child reviews are needed, use child PRs into a collector branch and one final PR to `main`/`staging`. Inspect workflow triggers first: drafts and collectors do not inherently suppress Actions. The parent owns shared-worktree teardown; collector integration does not mark the outcome shipped.

## The intent chain

Work enters as a committed artifact, not a transcript. `/dev-intent` brainstorms an idea with the originator into `intent/<date>-<slug>.md` — problem, proposed outcome, constraints, open questions — and a human flips `Status: draft` → `accepted` (never the agent on its own). The accepted file is the raw request for a `dev-task` run; the merge flips it to `shipped` with the PR as evidence. `feature` and non-trivial `bug`/`hotfix` tasks are expected to have one — the task offers to backfill when missing.

```txt
intent.md -> spec.md -> plan.md -> diff + tests -> PR findings -> new intent.md
```

Corrections and incidents that reveal unmet needs loop back as new intents (`/dev-learn` proposes the draft). Above the task chain sits the milestone layer, `.agent/roadmap.md` (goal, phases with closure criteria, statuses): week plans derive lanes to close its open phases, and `dev-doctor` fails a phase marked `done` without evidence.

Install `dev-intent` alongside the others:

```bash
npx skills add rkkmkkfx/dev-agent-skills --skill dev-intent -g --agent '*' -y
```

## Cross-agent specifics

One source for every agent: the `npx skills` installer (`--agent '*'` or per-agent `-a claude-code`, `-a codex`, …) ships the same `SKILL.md` files everywhere, and the `AGENTS.md` files inside `dev-task`, `dev-plan-sync`, `dev-intent`, and `dev-week-plan` are the compact mirrors Codex and Cursor read natively. No part of the chain is Claude-locked:

- **Confirmation gates** (`spec_gate`, merge prompts, acceptance flips): use the host's structured question tool when it is attached; otherwise lettered options in chat. The gate is the prose either way.
  - Claude Code: `AskUserQuestion`
  - Cursor: `AskQuestion` (host-injected; not on every model — some Auto / Grok routes fall back to inline chat)
  - Codex: `request_user_input` (Plan mode; Default mode needs `default_mode_request_user_input` / current Codex). A Default-mode card that auto-resolves empty is not a confirmation.
- **Plan convergence** is cross-agent by design: `reviewer_cmd` can point any agent at any other CLI — Cursor reviewing with `codex exec -`, Codex with `claude -p`, either with `gemini`. Without it, use a host subagent where available; with neither, the built-in checklist fallback runs and says so.
- **Tagged-task skill backstop:** plugin installs ship a native `UserPromptSubmit` hook (`skills/dev-task/scripts/on-prompt-submit.sh`) for Claude Code and hook-capable Codex hosts. When the prompt uses the `[subproject] [type?]` convention, the hook injects a reminder that names `dev-task` and the pipeline. It does not rewrite the prompt, does not block, and never writes the prompt to disk. Skills-only installs via `npx skills` do not install hooks — wire `UserPromptSubmit` manually (see "Never-skip tagged skill" below). Cursor does not consume `hooks/hooks.json`; it discovers skills via `.agents/skills/` / `AGENTS.md`.
- **dev-learn capture:** plugin installs ship a native `Stop` hook for Claude Code and hook-capable Codex hosts (`hooks/hooks.json`). Codex registers the command-only mirror `hooks/codex.json` in `.codex-plugin/plugin.json`; Claude additionally loads its progress mod from `hooks/hooks.json`. Claude Code auto-loads `hooks/hooks.json` — do not also list it in `.claude-plugin/plugin.json` (duplicate-file error; the plugin then loads no hooks). Skills-only installs via `npx skills` do not install hooks. For those Codex CLI installs, use the `notify` setting in `~/.codex/config.toml`:

  ```toml
  notify = ["bash", "-c", "bash <dev-learn-skill-dir>/scripts/capture.sh"]
  ```

  (adjust the path to your install; the script ignores its arguments). With neither host wired, run it manually — it is a deterministic backstop, not a dependency; the task's Learn step carries the loop regardless.
- **Tracker MCP/CLI:** configure the adapter for `dev-plan-sync.tracker` per agent — Atlassian MCP for Jira, `gh` / GitHub MCP for GitHub Issues, Linear MCP for Linear. With no adapter available, `dev-plan-sync`'s documented fallback applies: write the plan to a local file, tell the user to log manually, and keep the agenda cache.
- **Memory MCPs (`supermemory`, `mem0`):** HTTP servers, enabled per agent (and for Cursor Cloud via the MCP dropdown on cursor.com/agents). Prefer HTTP so Cloud VMs never see credentials. `needsAuth` or a missing server → `/dev-learn` skips that source; `.agent/memory.md` still runs.
- **Cursor:** a verifier agent in `.cursor/agents/` (runs the app, checks behavior against the spec contract, reports only — never fixes) slots into the Phase 7 independent evaluator and the Santa-loop rounds.
- **Cursor Cloud discovery:** Cursor loads `.agents/skills/`, `.cursor/skills/`, `.claude/skills/`, and `.codex/skills/` from the checkout (plus `~/.cursor/skills/` on the VM). It does **not** scan this plugin layout at `skills/`. This repo commits `.agents/skills/<name>` → `../../skills/<name>` so a just-in-time Cloud clone sees `/dev-task` and the rest without a saved environment. Regenerator: `bash scripts/install-cursor-skills.sh` (optional home-directory links for a Cloud VM; never writes `.agent/config.yml`). Do **not** auto-run `/dev-init` at session start — missing config uses built-in defaults and the task offers `/dev-init`; tracker sync self-skips without a `dev-plan-sync:` (or legacy `jira-plan-sync:`) block. Consuming repos still need `npx skills add`, **Sync Skills for Cloud Agents**, or their own committed `.cursor/skills` / environment `install`. A repo `.cursor/environment.json` is not shipped here: it would take precedence over a personal Cloud environment.

## Skills

| Skill | What it does |
|---|---|
| `dev-intent` | Interactive capture command (`/dev-intent`). Brainstorms an idea with the originator into `intent/<date>-<slug>.md` — problem, outcome, constraints, open questions — committed for human accept/reject; accepted intents feed routine tasks and week plans. Ships `new-intent.sh` (scaffold + `--list`). |
| `dev-task` | Orchestrates an optional-type `[subproject] [type?] <prompt>` task (or an accepted intent file) through isolated worktree setup, Scout, Roast Council, Spec (acceptance contract), Plan, Build, deterministic Verify plus UAT walk, PR review, merge confirmation, Learn, and a mandatory Teardown that removes the task worktree and accounts for every uncommitted change in it. |
| `dev-plan-sync` | Turns an approved plan into tracker tickets (parent + children, no Epics) on Jira, GitHub Issues, or Linear, and maintains a local agenda cache agents read before the API and update on every ticket transition. Config-driven per repo. Legacy install name / config header: `jira-plan-sync`. |
| `dev-init` | Interactive configuration command (`/dev-init`). Creates/updates the repo's `.agent/config.yml` that the other skills read — menu, prompts, or env-driven. Ships `init.sh` (with `--validate`) + a JSON Schema. |
| `dev-doctor` | Health-check command (`/dev-doctor`). Delegates local checks to deterministic scripts, reports compact pass/fail status, checks MCP reachability, agenda freshness, and intent/roadmap claims (done-without-evidence, shipped-without-outcome, stalled accepted intents), and never silently mutates. |
| `dev-learn` | Post-review knowledge-distillation command (`/dev-learn`). After PR review and user confirmation, distills concise, provenance-backed rules into `.agent/memory.md` and proposes confirm-gated config promotion. Corrections that reveal unmet needs loop back as `/dev-intent` drafts. |
| `dev-week-plan` | Plans a period of work for execution by several concurrent sessions. Verifies the agenda cache against reality before planning from it, reads accepted intents and the `.agent/roadmap.md` milestone layer first, draws lane boundaries from collision surface rather than topic, and emits one self-contained brief per lane plus a `MERGE-QUEUE.md` that pre-allocates merge order, migration numbers, file ownership, and global single-writer resources. Output feeds straight into tagged `dev-task` prompts. |

## Configure (`/dev-init`)

Both skills read one per-repo config file: `.agent/config.yml`. Create it with the **`dev-init`** skill — install it alongside the others, then run the command.

**Install `dev-init` (ships the `init.sh` script + schema):**

```bash
npx skills add rkkmkkfx/dev-agent-skills --skill dev-init -g --agent '*' -y
```

**Then configure — three ways:**

1. **Ask your agent** (Claude Code and friends): type **`/dev-init`** (or "configure dev-agent-skills"). The agent presents a menu in the host's question UI (`AskUserQuestion` / Cursor `AskQuestion` / Codex `request_user_input`), collects the settings, and writes `.agent/config.yml` for the current repo.
2. **Terminal menu** (needs a TTY): run the installed script directly —
   ```bash
   bash <dev-init-skill-dir>/scripts/init.sh            # e.g. ~/.claude/skills/dev-init/scripts/init.sh
   bash <dev-init-skill-dir>/scripts/init.sh --show     # print current config
   bash <dev-init-skill-dir>/scripts/init.sh --migrate  # rewrite leftover jira-plan-sync: / use_jira
   bash <dev-init-skill-dir>/scripts/init.sh --defaults # placeholder to hand-edit
   bash <dev-init-skill-dir>/scripts/init.sh --help
   ```
   It detects the current repo (`git rev-parse --show-toplevel`) and writes `.agent/config.yml` there; a prior config is backed up to `.agent/config.yml.bak`.
3. **Env-driven / CI** (non-interactive) — agents use this under the hood:
   ```bash
   SKILLS=plan,routine \
   PLAN_TRACKER=jira PLAN_SITE=your-org.atlassian.net PLAN_CLOUD_ID=... \
   PLAN_ROUTES="projects/web/**|WEB;projects/platform/**|INFRA|INFRA-1;legacy/**|SKIP" \
   bash <dev-init-skill-dir>/scripts/init.sh --env
   ```
   Env keys: `SKILLS` (`plan`,`routine`; `jira` is a legacy alias of `plan`), `PLAN_{TRACKER,SITE,CLOUD_ID,OWNER,REPO,WORKSPACE,TEAM,ASSIGNEE_NAME,ASSIGNEE_ID,T_TODO,T_IP,T_DONE,DEDUP,EPICS,AGENDA_DIR}`, `PLAN_ROUTES` (`glob|PROJECT|EPIC` items joined by `;`), `JIRA_*` aliases of `PLAN_*`, `ROUTINE_{BRANCHES,MEMORY,ROUNDS,ASK_MERGE,SPEC_GATE,PLAN_REVIEW,REVIEWER_CMD,USE_TRACKER,BRANCH_PATTERN,COMMIT_CONV,PR_TEMPLATE,ATTRIB}`, `ROUTINE_USE_JIRA` (legacy alias of `USE_TRACKER`), `ROUTINE_SUBS` (`name|path|test` items joined by `;`).

Full schema: [`skills/dev-init/config.example.yml`](skills/dev-init/config.example.yml). Every key is optional; omit a skill's block to use its built-in defaults. Full-repo clones can also use the wrapper `bash scripts/init.sh`.

## Self-teaching (`/dev-learn`)

The skills learn your repo's dev process instead of being told it. The loop:

```
task runs → PR review → user confirmation → Learn distills → promote to config → Scout reads next task
```

- **Capture** — each task ends with a **Learn** step that records signals (commands you ran, corrections you made, review findings, merge/branch/ticket patterns) into `.agent/memory.md` → `## Learned conventions` (rule · evidence · confidence · last-seen). Rows use a concise schema so Scout can reload them.
- **Distill + promote** — run **`/dev-learn` only after PR review and user confirmation**. It deduplicates observations, raises confidence on repeats, writes only confirmed memory rows, and proposes promoting stable rules into `.agent/config.yml` (e.g. a subproject's `test` command or `branch_pattern`).
- **Continuity snapshot** — `.agent/state.md` keeps a short hybrid project handoff with generated Git facts plus curated goals, blockers, decisions, and next action. Fresh sessions read it before reconstructing context.
- **Correction feed** — explicit user corrections may be captured in `.agent/corrections.jsonl`; `/dev-learn` distills them alongside commands, review findings, and branch/ticket patterns.
- **Guardrails** — provenance on every rule, newer explicit instructions override learned ones, everything is in-repo and shows up in PRs, and secrets are never recorded.

Install `dev-learn` alongside the others (it isn't pulled in by the other skills):

```bash
npx skills add rkkmkkfx/dev-agent-skills --skill dev-learn -g --agent '*' -y
```

**Never-skip tagged skill (mechanical).** Claude Code and Codex sometimes skip `dev-task` when the user writes `[subproject] [type] …` without a `/dev-task` slash command. Plugin installs wire `scripts/on-prompt-submit.sh` to the native `UserPromptSubmit` event so a tagged prompt injects a reminder that names the skill files and the pipeline. The hook is extraction, not judgment: it does not rewrite the raw request (Enhance is not a phase). Keep that hook enabled. For a skills-only Claude Code install, add this to `~/.claude/settings.json` (or the project `.claude/settings.json`):

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "bash ~/.claude/skills/dev-task/scripts/on-prompt-submit.sh" }] }
    ]
  }
}
```

Codex skills-only: the same command under `UserPromptSubmit` in `~/.codex/hooks.json` (or the project `.codex/hooks.json`), pointing at `~/.codex/skills/dev-task/scripts/on-prompt-submit.sh`.

**Never-skip capture (mechanical).** `dev-learn` ships `scripts/capture.sh` — a deterministic backstop that scrapes git signals (branch kind, commit convention, changed dirs, merge counts) into `.agent/observations.jsonl` for `/dev-learn` to fold in. It stores only *derived* signals (no commit messages/diffs), so no secrets leak. It is opt-in per repository: it runs only where `.agent/config.yml` exists (create it with `/dev-init`) and leaves every other repo untouched; `capture.sh --force` captures anyway. Plugin installs wire it automatically to the native `Stop` event in Claude Code and hook-capable Codex hosts. Keep that hook enabled in the host. Avoid also registering a manual capture hook or `notify` callback for the same installation. For a skills-only Claude Code install, wire it manually:

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "bash ~/.claude/skills/dev-learn/scripts/capture.sh" }] }
    ]
  }
}
```

Gitignore the machine-local scratch it writes (the curated `.agent/memory.md` + `.agent/config.yml` stay committed):

```gitignore
.agent/observations.jsonl
.agent/.last-capture-*
```

**Optional — external memory bridge.** If you run a project-memory layer (mempalace, claude-mem, Claude native, Codex Memories, Supermemory, or Mem0), set `dev-learn.memory_sources` in `.agent/config.yml`. `/dev-learn` then **pushes** confirmed rules up to MCP-backed stores (teaching your cross-project memory about this repo) and can **guarded-pull** repo-scoped conventions back as candidate rows — repo-scoped, secret-filtered, confirm-gated. `codex` is file-local (`$CODEX_HOME/memories/`) and has no write API: pull is guarded, push is the Codex session generating memories on its own schedule. `supermemory` and `mem0` are HTTP MCPs and work on Cursor Cloud when enabled there (prefer HTTP so credentials stay out of the VM); `needsAuth` is a skip, not a blocker. The bridge no-ops when the named store is absent, so the in-repo loop stays fully portable. Push is low-risk; pull defaults to `guarded` (never imports other projects' notes or secrets into the committed file).

## Install as a Claude Code plugin marketplace

This repo is also a Claude Code plugin marketplace (`.claude-plugin/marketplace.json`). From Claude Code:

```txt
/plugin marketplace add rkkmkkfx/dev-agent-skills
/plugin install dev-agent-skills@dev-agent-skills
```

This installs all eight skills as one plugin, ships the same `SKILL.md` files as the `npx skills` path above, and updates via `/plugin marketplace update dev-agent-skills`.

## Install globally for all supported agents

```bash
npx skills add rkkmkkfx/dev-agent-skills \
  --skill dev-task \
  -g \
  --agent '*' \
  -y
```

## Install globally for Claude Code only

```bash
npx skills add rkkmkkfx/dev-agent-skills \
  --skill dev-task \
  -g \
  -a claude-code \
  -y
```

## Install globally for Codex only

```bash
npx skills add rkkmkkfx/dev-agent-skills \
  --skill dev-task \
  -g \
  -a codex \
  -y
```

## Install into current project only

Run from the project root:

```bash
npx skills add rkkmkkfx/dev-agent-skills \
  --skill dev-task \
  -a claude-code \
  -a codex \
  -y
```

No `-g` means project-local install.

## List skills before installing

```bash
npx skills add rkkmkkfx/dev-agent-skills --list
```

## Update installed skills later

After this repo changes, refresh an installed global copy:

```bash
npx skills update dev-task -g -y
```

Refresh a project-local copy from the project root:

```bash
npx skills update dev-task -y
```

Refresh every installed global skill:

```bash
npx skills update -g -y
```

If an agent still shows old instructions after updating, restart that agent so it reloads its installed skills.

## Usage

```txt
/dev-task [web] [bug] plan-only: investigate cached customer data
/dev-task [web] [feature] intent/2026-09-08-progress-events.md
```

The type tag may be omitted. Supported canonical types are `bug`, `feature`, `hotfix`, `chore`, `refactor`, `research`, `docs`, `test`, and `jira`. Approved aliases are `fix|defect` → `bug`, `enhancement|improvement` → `feature`, `maintenance|cleanup` → `chore`, `investigate|exploration|spike` → `research`, `documentation` → `docs`, and `testing|tests` → `test`. `jira` is an explicit-only coordination type that routes to the Jira subskill.

When no explicit type or alias is supplied, the resolver checks prompt signals in hotfix-first order: hotfix (`urgent`, `production outage`, `security patch`), bug (`failure`, `regression`, `error`, `broken`), feature (`add`, `support`, `introduce`), refactor (`rename`, `reorganize`, `simplify`), docs (`document`, `README`, `guide`), test (`test`, `coverage`, `assertion`), then research (`investigate`, `evaluate`, `compare`). It never infers `jira`; if nothing matches, it returns `chore`. Explicit recognized types and aliases always override inferred signals, and downstream task cards, subskills, branches, and reports use the canonical value. The deterministic implementation is `skills/dev-task/scripts/resolve-task-type.sh`.

Or just write a tagged task if your agent auto-discovers skills:

```txt
[download-service] [feature] Add progress events during zip creation
[platform] [jira] Reconcile the open Jira agenda with shipped work
```

Plugin installs inject a `UserPromptSubmit` reminder on those `[]` tags so Claude Code and Codex are less likely to skip `dev-task` just because the slash command was omitted. The reminder does not rewrite the prompt.

Use `[jira]` for explicit Jira coordination work. It routes to the Jira subskill and the Jira adapter of `dev-plan-sync`; it is never inferred from ordinary task wording. GitHub / Linear tracking uses `dev-plan-sync` with `tracker:` set, not a separate type.

### Migrating from routine-developer-task

Install `dev-task` using the commands above and update saved invocations to `/dev-task`.
Remove the old installed skill from each agent/scope where it was installed to avoid duplicate discovery.
In `.agent/config.yml`, rename the `routine-developer-task:` header to `dev-task:`, preserving its contents.
The legacy header remains supported when `dev-task:` is absent; when both exist, `dev-task:` wins without merging.
`dev-init` migrates the legacy header when preserving a task block during configuration writes.
The `SKILLS=routine` selector and `ROUTINE_*` environment variables remain supported.
Restart your agent after reinstalling so it discovers the new skill name.

### Migrating from jira-plan-sync

From the consuming repo, after the updated `dev-init` is installed:

```bash
bash <dev-init-skill-dir>/scripts/init.sh --migrate
# optional: also delete leftover jira-plan-sync skill installs (home + this repo)
bash <dev-init-skill-dir>/scripts/init.sh --migrate --purge-old-skills
```

`--migrate` rewrites `.agent/config.yml` in place (backup: `.agent/config.yml.bak`):

- `jira-plan-sync:` → `dev-plan-sync:` (if both exist, the canonical block wins)
- `routine-developer-task:` → `dev-task:` (same precedence)
- `use_jira` → `use_tracker` (if both exist, `use_tracker` wins)
- does **not** move `docs/jira` or change `agenda_dir`

It then lists leftover `jira-plan-sync` directories under `~/.{claude,codex,cursor}/skills/` and the repo's `.claude` / `.codex` / `.cursor` / `.agents` skill trees. `--purge-old-skills` removes those leftovers. Install the renamed skill and restart the agent:

```bash
npx skills add rkkmkkfx/dev-agent-skills \
  --skill dev-plan-sync -g --agent '*' -y
```

`/dev-init` offers the same migrate action from its menu. `--validate` warns when leftover headers remain.

Until you migrate, the new skills still read the old keys. `SKILLS=jira` and `JIRA_*` / `ROUTINE_USE_JIRA` remain supported as aliases of `SKILLS=plan` and `PLAN_*` / `ROUTINE_USE_TRACKER`.

## Safety rules

- Never commit or push directly to `main`, `master`, `staging`, `production`, `prod`, or `release`.
- Always create a task branch and use a PR flow.
- Never merge without explicit user confirmation.
- Save repeatable operational details to project memory.
- Never store secrets in memory.

## Recommended project memory file

For each project, keep durable notes in:

```txt
.agent/memory.md
```

Use `skills/dev-task/templates/agent-memory.md` as a starter.


## Experimental dev-spine (opt-in)

Run `/dev-init` and choose **Configure dev-spine** for interactive setup, or use `SKILLS=spine SPINE_ENABLED=true SPINE_MODE=auto bash skills/dev-init/scripts/init.sh --env`. Existing skill blocks are preserved when only Spine settings change.

The optional `dev-spine` skill adds file-backed nested scopes for long-running tasks. Install with `npx skills add` as with the other skills, then use the bundled Node.js CLI (`skills/dev-spine/scripts/spine.mjs`). It persists compact scope results at `.agent/spine/<task-id>.json` within a task worktree. Run `node --test skills/dev-spine/tests/*.test.mjs` for its unit tests.

This is a Spine-inspired projection, not direct interception or replacement of Codex/Claude/Cursor model context. The existing phase handoffs and safety gates remain authoritative. Generated scope state should not contain secrets.

### Claude Code/Desktop: plugin hooks versus skills-only installation

`npx skills add` installs skill definitions but does **not** register this repository's lifecycle hooks. To enable Spine context restoration in Claude Code/Desktop Code sessions, install the **Claude plugin** instead:

```sh
claude plugin marketplace add rkkmkkfx/dev-agent-skills
claude plugin install dev-agent-skills@dev-agent-skills
```

If the marketplace is already registered, use `claude plugin marketplace update dev-agent-skills` followed by `claude plugin update dev-agent-skills@dev-agent-skills`. The Claude plugin loader discovers `hooks/hooks.json` automatically; do not duplicate the hooks registration in `.claude-plugin/plugin.json`. Start a new session after installing or updating. Remove or disable duplicate globally installed skills if they shadow plugin-provided skills.

The hook dispatcher reads state from the task worktree. It does not initialize tasks or replace the harness's own model history. For Codex and Cursor, verify hook support in the host rather than assuming a skills-only install wires lifecycle events.


## Live development progress

After installing the plugin or skill, use dev-task normally. **No progress commands or
extra setup are required.** The agent starts and maintains progress automatically.

`dev-task` records explicit phases, blockers, and check evidence in
`.agent/progress/<task-id>.json` inside the task worktree. This is a local status view;
canonical handoffs and verification still decide completion.

- **Claude plugin:** a native Mods panel (Claude Code 2.1.299+) opens automatically,
  with tasks labelled by worktree and a **Live development progress** setting. Desktop rendering
  uses the same documented host API; it still needs a live Mac smoke test.
- **Codex:** a native-plan payload for the agent to submit when `update_plan` is attached,
  plus host-provided running summaries where available. No custom MCP panel is installed.
- **Skills-only / other hosts:** the same recorder and readable status, with text fallback
  when Node or UI tools are unavailable.

Maintainer/agent reference: [internal adapters and validation](skills/dev-task/references/progress.md).
The recorder is bundled with dev-task and does not require dev-spine. No transcripts,
credentials, or automatic claims of success are collected. Portable command hooks live
in both `hooks/hooks.json` and `hooks/codex.json`; the hook regression checks their parity.

## License

[MIT](LICENSE)
