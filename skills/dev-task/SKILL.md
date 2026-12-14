---
name: dev-task
description: Use when executing a tagged routine developer task that needs consistent scoping, isolated repository work, planning, verification, review, or project-memory updates.
---

# Dev Task Skill

**Automatic progress:** installation is the only user setup. When this skill runs,
initialize/resume progress and maintain native plan updates or concise chat updates yourself.
Never ask the user to run progress scripts, open a panel with a command, select a worktree,
or read an operations guide. Read `references/progress.md` for your internal adapter steps.
If runtime or UI support is absent, continue reporting progress in chat automatically.

## Non-negotiable execution contract

The task is a phase pipeline with clean context boundaries:

```txt
Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown
```

Each phase emits one compact handoff artifact at `.agent/handoffs/<task-id>/<phase>.md`; the next phase reads only that artifact plus the files it must inspect. Do not carry raw repository dumps, full logs, or exploratory narration across a boundary. After writing a handoff, start the next phase with a clean context when the host supports it; otherwise simulate the boundary by discarding prior phase text and reloading only the handoff. Do not begin tracker sync or code planning until Roast emits a hard verdict. Do not begin Build before the acceptance contract exists (Phase 3) and, when `spec_gate` gates the task, is confirmed by the user. Do not edit the main working directory: all task work, including plan artifacts, code, tests, and task-local notes, happens in `.worktrees/<task-id>` — unless the task is a declared **main-checkout task** (Phase 0), which is the only exception.

**The task is not finished when the PR merges.** Teardown (Phase 10) is mandatory and runs before the final report — see that phase for why and how.

If a phase fails, stop at that boundary, preserve the filtered evidence, and repair or ask before advancing. A green build is represented by the command exit code; never infer it from an agent-generated summary.

## Purpose

Handle routine developer work from a compact tagged prompt:

```txt
[subproject] [type?] <custom prompt>
```

Examples:

```txt
[admin-plugin] [bug] Fix broken license download for trial users
[download-service] [feature] Add progress events during zip creation
[web] [refactor] Move customer area API calls to shared client
[download-service] [feature] intent/2026-09-08-progress-events.md
```

An accepted **intent file** may stand in as the request: naming `intent/<file>.md` as (or in) the
prompt makes the file's Problem and Proposed outcome the raw request. `feature` and non-trivial
`bug`/`hotfix` tasks are expected to have one — Phase 0 offers to backfill via `/dev-intent` when
missing; `chore`/`docs`/`test`/`research` never require it. The intent's lifecycle and the
acceptance rule (a human flips `draft` → `accepted`, never the agent on its own) belong to the
`dev-intent` skill.

Supported task types:

- `bug`
- `feature`
- `hotfix`
- `chore`
- `refactor`
- `research`
- `docs`
- `test`
- `jira`

The canonical list is fixed: `bug`, `feature`, `hotfix`, `chore`, `refactor`, `research`, `docs`, `test`, and `jira`. The type tag is optional. `jira` is explicit-only and is not inferred from ordinary prompt wording. These approved aliases normalize to the corresponding canonical value:

| Canonical type | Approved aliases |
|---|---|
| `bug` | `fix`, `defect` |
| `feature` | `enhancement`, `improvement` |
| `hotfix` | — |
| `chore` | `maintenance`, `cleanup` |
| `refactor` | — |
| `research` | `investigate`, `exploration`, `spike` |
| `docs` | `documentation` |
| `test` | `testing`, `tests` |
| `jira` | — |

Resolve the type before loading a subskill or creating the task card. Normalize a recognized explicit canonical type or alias first; an explicit value therefore always takes precedence over conflicting prompt wording. When the type tag is omitted, infer from prompt signals in this order:

| Inference result | Signals |
|---|---|
| `hotfix` | `urgent`, `production outage`, `security patch` |
| `bug` | `failure`, `regression`, `error`, `broken` |
| `feature` | `add`, `support`, `introduce` |
| `refactor` | `rename`, `reorganize`, `simplify` |
| `docs` | `document`, `README`, `guide` |
| `test` | `test`, `coverage`, `assertion` |
| `research` | `investigate`, `evaluate`, `compare` |

Hotfix signals are checked first so urgent production work is classified as `hotfix` even when another signal is also present. If no inference signal matches, use `chore`. The deterministic implementation is [`scripts/resolve-task-type.sh`](scripts/resolve-task-type.sh); its output is the canonical type used for the task card, subskill selection, branch naming, and reporting. If subproject is missing, inspect the repository and infer the most likely package/module.

**Host backstop (mechanical).** Plugin installs ship a native `UserPromptSubmit` hook (`scripts/on-prompt-submit.sh`) for Claude Code and hook-capable Codex hosts. When the submitted prompt uses the `[subproject] [type?]` convention, the hook injects a reminder that names this skill and the pipeline; it does **not** rewrite the raw request and it does not replace Phase 0. Skills-only installs need manual wiring — see README. Cursor does not consume `hooks/hooks.json`; it discovers this skill via `.agents/skills/` / `AGENTS.md`.

---

# Configuration

Read `.agent/config.yml` (`dev-task:` block) in the working repo before acting. For older configurations, use the `routine-developer-task:` block only when `dev-task:` is absent; never merge the two blocks. Generate or edit it with the `/dev-init` skill. All keys are optional — fall back to the defaults shown:

| Key | Default | Use |
|---|---|---|
| `protected_branches` | `[main, master, staging, production, prod, release]` | Never commit/push directly to these (see `scripts/protect-branch.sh`). |
| `memory_file` | `.agent/memory.md` | Where durable project notes are read/written. |
| `review_rounds` | `3` | Max Santa-loop PR review rounds. |
| `ask_before_merge` | `true` | Require explicit user confirmation before merge. |
| `spec_gate` | `risk` | Acceptance-contract confirmation: `risk` (confirm for non-low-risk tasks), `always`, `never`. The contract is written and walked either way. |
| `plan_review` | `never` | Independent plan review before Build (convergence gate): `never`, `risk` (high-risk cards), `always`. |
| `reviewer_cmd` | — | How to call an external AI CLI reviewer; receives the plan pack on stdin, prints `CONVERGED` or `REVISE: ...`. Unset → host subagent → built-in checklist. |
| `use_tracker` | `true` if a `dev-plan-sync:` (or legacy `jira-plan-sync:`) block exists, else `false` | When `false`, skip the tracker handoff entirely — for pet / personal projects with no tracker. Legacy `use_jira` is still read. |
| `branch_pattern` | `agent/{subproject}/{type}-{slug}` | Branch naming (matches the prose examples in this skill). Tokens: `{type}` (bug/feature/…), `{subproject}` (tag, omitted if none), `{slug}` (kebab summary), `{ticket}` (tracker key when `use_tracker`). |
| `commit_convention` | `conventional` | `conventional` (`type(scope): …`, scope = subproject) or `plain`. |
| `pr_template` | — | Path to a PR body template; fill it instead of free-form. |
| `attribution` | `true` | Include the tool/co-author trailer in commits. Set `false` to omit. |
| `subprojects` | `{}` | Tag → path (**or** an object with per-subproject commands). **Optional** — omit for a single-package project and the skill infers. |

**Per-subproject commands.** A subproject value may be a bare path or an object `{ path, test, lint, build, typecheck, dev }`. When set, run the matching command for verification/build instead of guessing:

```yaml
subprojects:
  web: projects/websites/site                 # bare path
  api: { path: projects/services/api, test: "npm test -w api", typecheck: "tsc -p api" }
```

Prefer the configured command for the active subproject at each verify step (test → `test`, type-check → `typecheck`, etc.); fall back to inference only when unset.

**Pet / personal projects** (no subprojects, no tracker): set `use_tracker: false` and leave `subprojects` empty — or skip the config file entirely and rely on the defaults (only the tracker handoff differs, and it self-skips when there's no `dev-plan-sync:` / `jira-plan-sync:` config). Run `/dev-init` → configure `dev-task` only.

If `.agent/config.yml` is absent, use the defaults and offer to run `/dev-init`.

**Self-teaching.** Read `memory_file` (default `.agent/memory.md`) at task start — its `## Learned conventions` are soft rules learned from prior work (verify commands, branch/commit style, corrections). End each task with the **Learn** step (capture new/repeated signals). Tag each new row `Lands in: splitter` when it changes how later work is cut (blast radius, file ownership, an invariant the next brief must carry) and `Lands in: worker` otherwise; untagged rows default to worker. Run `/dev-learn` to distill them and promote stable ones into config. A newer explicit user instruction always overrides a learned rule.



### Automatic dev-spine activation (optional)

Before starting a new task, inspect the top-level `dev-spine:` settings in `.agent/config.yml`. An absent block or `enabled: false` means no Spine; preserve the ordinary handoff flow. For `enabled: true`:
- `mode: manual`: activate only on explicit user request.
- `mode: always`: activate on every `dev-task`.
- `mode: auto`: activate only when the task complexity is at least `min_complexity` (`low|medium|high`). Assess complexity by scope/blast radius, files and dependencies, and expected iteration length; do not infer from model confidence.
- Use the installed `dev-spine` script with `ensure --task <task-id> --title "<task goal>" --root <task-worktree>` after worktree creation. Ensure is idempotent and never wipes an existing task tree. In a task migrated from older handoffs, retain the existing handoffs and create scopes only for remaining work.
- During long phases, use `open/close/block/resume`; at phase boundaries include the `context` projection in the canonical handoff.
- If the CLI fails, surface the failure and preserve handoffs; do not silently recreate state. Never execute in a protected checkout or bypass confirmation/verification gates.

# Operating Principles

## Be usage-limit aware

Default to minimum-context execution.

Prefer:

- `git diff --stat`
- `git diff --name-only`
- targeted file reads
- `rg`
- `git grep`
- symbol search
- small test subsets
- short terminal output
- summarized logs

Avoid unless necessary:

- reading whole repositories
- dumping full files
- running full test suites early
- pasting long logs
- repeated explanations
- broad package searches without filters
- rewriting unrelated files

When terminal output is large:

- pipe through `head`, `tail`, `sed`, `awk`, `grep`, or `rg`
- use `rtk` when installed
- summarize before reasoning
- keep only actionable errors

When communicating with the user:

- use compact status updates
- avoid repeating the full plan after every step
- store decisions in a short working note instead of re-explaining them

If `caveman` mode is available, use it for internal progress and terminal summaries, but keep final reports readable.

---

## Checks, returns, and gates

A loop lives inside a phase. The graph lives between phases and between lanes. Do not choose one.

**The check is the loop.** Write the condition first, in a form a program can evaluate:

- GREEN: the test command exits 0
- GREEN: every acceptance criterion has evidence (exit code, artifact path, or user confirmation)
- GREEN: the diff touches only files the plan named
- NOT A CHECK: the output looks good; the model is confident; no errors were raised

Absence of an error is not evidence of correctness. That is why UAT walks every criterion after the commands go green.

**Return the unit, not the batch.** When a check, a criterion, or a review finding is red, the return carries four fields and a scope cap:

```txt
UNIT      <the check, criterion, or finding>
VERDICT   red
REASON    <what failed>
EVIDENCE  <command + exit code, or path:line>
SCOPE     fix this unit only; do not rewrite green units
```

A green unit that is sent back comes back different, not better. After three corrections of the same unit, stop: the fault is in the plan that produced it, and the loop cannot see the plan.

**Gate on blast radius, not confidence.** Confidence is the one input the model can influence; do not use it as a threshold. Sort work by how expensive a mistake is to undo:

- Reversible and contained — copy, a test, an isolated function with coverage. This lane is already open (local edits, tests, draft PRs).
- Reversible but wide — a shared utility, a schema addition, a lockfile. Deterministic checks plus the existing confirmation list.
- Hard to reverse — migrations against shared/prod data, deletions of production data, anything that moves money, CI that gates deploys. This lane does not open. A threshold set very high is not the same thing: thresholds get adjusted.

The human stays on the merge (`ask_before_merge`) and on irreversible work. They do not review intermediate output.

**If the transform can be described without the words judge, decide, assess, or summarize, it is a script.** Merging Roast findings, ranking files, deduplicating memory rows, and comparing exports are code nodes. Running them through a model adds cost, latency, and variance to a step that had none.

---

## Protected branch safety

Never commit or push directly on protected/mainline branches:

- `main`
- `master`
- `staging`
- `production`
- `prod`
- `release`
- any branch configured as protected in GitHub/GitLab/Bitbucket

Before any commit or push, check the current branch:

```sh
git branch --show-current
```

If the current branch is protected:

1. stop immediately
2. create a task branch
3. move changes there
4. continue only from the task branch

Default branch format:

```txt
agent/<subproject>/<type>-<short-slug>
```

Safe guard:

```sh
CURRENT_BRANCH="$(git branch --show-current)"
case "$CURRENT_BRANCH" in
  main|master|staging|production|prod|release)
    echo "Refusing to commit/push on protected branch: $CURRENT_BRANCH"
    exit 1
    ;;
esac
```

If changes already exist on a protected branch:

```sh
git switch -c agent/<subproject>/<type>-<short-slug>
git status --short
```

Never run:

```sh
git push origin main
git push origin master
git push origin staging
```

unless the user explicitly asks for a branch administration operation and confirms it.

---

## Running as one lane among several

### Delivery boundary for related tasks

For related subtasks of one complex request in one repository, default to **one delivery branch and one PR** to the intended final target (`main`, `staging`, or the repository's chosen mainline). A subtask, ticket, commit, or phase is not automatically a PR boundary. Keep unrelated or independently released work separate; explicit user/repository delivery policies take precedence.

Record the parent task, included subtasks, delivery owner, branch, PR base, and final target in the task card and plan. Sequential subtasks reuse the parent's branch/worktree and retain their own acceptance evidence. Run Build and Verify/UAT per subtask, review the combined diff, then create/update the single PR when the combined outcome is ready. Children do not create PRs, merge, or tear down shared resources; the parent owns finalization and teardown. Parallel writers still need isolated worktrees.

Use a **collector branch** when separate child reviews or parallel integration justify it. Create it from the final target, base child branches/PRs on it, and open one collector-to-final-target PR after integration. Record this topology in every child handoff. Use explicit `gh pr create --base <recorded-base> --head <delivery-branch>` with title/body/draft options; the bundled helper has no base argument, so do not rely on its default for collectors. Review against the recorded base. Merge authorization applies to child and final PRs. A collector merge is integrated, not shipped: defer intent `shipped` and delivery-level tracker completion until the final-target merge. Keep the collector until final delivery; children never remove a parent's worktree or branch.

Before choosing topology to reduce CI, inspect `.github/workflows/` triggers and required checks. `pull_request` branch filters match the **base** branch; broad `push`, `pull_request`, or `pull_request_target` triggers can still run for child work. Drafts and collector branches do not inherently suppress Actions. Batch pushes at useful verified checkpoints where practical while preserving remote backups and review fixes. If filters need changing, propose the exact change and obtain CI/CD authorization; never bypass required checks or add skip-CI markers silently. Validate the integrated result locally and require the final PR's required checks before merge. See [GitHub workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax).

### Native stacked PRs and CI

Use native stacks for dependent changes that benefit from separate reviews, not as a CI optimization by themselves. Unlike ordinary branch-to-branch PRs, every native stack layer triggers PR workflows as though it targets the stack's trunk. A `main` branch filter therefore does not restrict CI to the bottom layer. Record the trunk, layer order, and delivery owner in the plan; keep one PR as the default when separate reviews add no value.

When CI changes are authorized:

- Inspect existing triggers, required-check names, and merge rules first. Keep lightweight checks on every PR; do not split cheap jobs merely to introduce stacking.
- Cancel superseded PR runs with workflow-level concurrency keyed by workflow, event, and PR number/ref. Do not group by stack: that could cancel another layer's required checks. Restrict cancellation to PR events:

  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.event_name }}-${{ github.event.pull_request.number || github.ref }}
    cancel-in-progress: ${{ github.event_name == 'pull_request' }}
  ```

- Only gate expensive jobs to the top layer when the delivery policy prevents untested lower layers from shipping independently. **Skipped jobs count as successful**, even when required; the condition alone does not enforce that policy. Otherwise test every independently mergeable layer or use a collector with a fully tested final PR. For a workflow handling `pull_request`, mainline `push`, and optionally `merge_group`, the job condition is:

  ```yaml
  if: >-
    github.event_name != 'pull_request' ||
    github.event.pull_request.stack == null ||
    github.event.pull_request.stack.position == github.event.pull_request.stack.size
  ```

- If a merge queue is enabled, include `merge_group: { types: [checks_requested] }` under `on` and run all required checks on that event. Preserve existing required-check names; report any necessary ruleset changes explicitly.
- Validate syntax and behavior for standalone PRs, lower/top stack layers, mainline pushes, and merge groups. Recheck the combined head after rebases or stack changes before delivery. Local expression checks do not establish live GitHub acceptance. Top-only gating saves expensive jobs, not the per-PR workflow runs themselves.

References: [stack CI metadata and optimization](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/optimizing-ci-for-stacked-pull-requests), [skipped-job behavior](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-jobs-with-conditions), [merge-group events](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#merge_group).

When several sessions work the same repo concurrently — typically from a `dev-week-plan` lane
plan — the isolated worktree stops being sufficient. It prevents *file* collisions inside your
own tree; it does nothing about resources that exist once for the whole repository.

**At task start, look for a lane plan.** A plan directory (commonly `docs/plans/<date>-<slug>/`)
containing `lane-*.md` files means you are one lane of several. Read its `MERGE-QUEUE.md` and
your own lane brief before Scout, and honour what is already allocated:

| Resource | Rule |
|---|---|
| **The merge queue** | One lane merges at a time. Claim it in `MERGE-QUEUE.md`, merge, wait for the pipeline to go green, then release. Merging onto a red pipeline makes the failure unattributable between lanes. |
| **Ordered migration numbers** | Use the number pre-allocated to your lane. Never take "the next one" by looking at the directory — a concurrent lane is doing the same thing and you will both pick it. |
| **Exclusively-owned files** | A large shared file has one owner for the period. If you need it and another lane owns it, queue; do not edit it and hope the merge resolves. |
| **Global single-writer state** | DNS, edge config, a cloud console, a shared staging database. One holder for the period; request the change through them. |
| **The main checkout** | Reserved for whichever lane needs live verification. Do not use it as scratch space. |

**Releasing what you consumed happens at Teardown (Phase 10, step 4)** — the queue, the
migration number, the file claim, and your lane brief's Status block. Another lane is blocked
on each.

If no lane plan exists, none of this applies; work normally. But a plan directory whose
`MERGE-QUEUE.md` is **missing** is not the same as no plan: `dev-week-plan` always emits one
alongside the lane files, so its absence means a partial or damaged plan. Say so before
proceeding, rather than silently downgrading to unprotected solo execution.

## Repeatable project knowledge memory

When the agent discovers reusable operational knowledge, capture it as project memory or a durable project note.

Examples:

- SSH host/user/port, without passwords or private keys
- server aliases
- deployment commands
- build/rebuild commands
- service restart commands
- important paths on the server
- log locations
- project-specific workflow details
- tracker project keys
- GitHub repo conventions
- staging/prod URL mappings
- package manager choice
- required Node/Python versions
- known CI quirks
- “do not do X” safety rules

Do not store secrets:

- passwords
- private keys
- tokens
- API keys
- session cookies
- `.env` values

Instead store references:

```txt
SSH access exists via known user/IP; private key is local and must not be copied into notes.
```

Whenever a repeatable detail is discovered, add a short memory entry:

```txt
Project memory candidate:
- Context:
- Reusable fact:
- Where it was verified:
- Secret-free note:
```

If the environment has a memory tool, save it.

If the environment does not have a memory tool, update the nearest durable project note, for example:

```txt
.agent/memory.md
.agent/project-notes.md
docs/agent-notes.md
AGENTS.md
CLAUDE.md
.cursor/rules
```

Before starting a new task, read existing project memory first.

---

## Respect confirmation gates

Never merge PRs without explicit user confirmation. Gate on blast radius, not confidence — see Checks, returns, and gates. Ask through the host's structured question tool when it is attached (`AskUserQuestion` on Claude Code, `AskQuestion` on Cursor, `request_user_input` on Codex); otherwise lettered options in chat. An empty or timed-out Codex Default-mode card is not a confirmation.

**Already open** (reversible and contained):

- local code edits
- local tests
- creating a branch
- creating a PR draft
- adding implementation notes to the tracker if the user already asked to update tickets
- non-destructive formatting/lint fixes related to the task

**Confirm** (reversible but wide):

- confirming the acceptance contract when `spec_gate` gates the task (Phase 3)
- dependency upgrades with broad lockfile changes
- deleting files
- force-push
- non-gating CI changes (optional jobs, comments, non-required checks)
- merging PR
- closing tracker tickets

**Does not open** (hard to reverse — a human must act; do not treat a high-confidence trajectory as permission):

- database migrations against shared/staging/prod
- production data writes, or anything that moves money
- CI that gates deploys (required checks, deploy workflows, production environment gates)

---

## Use existing project skills and plugins

Use installed/vendor skills when relevant:

- `dev-plan-sync` after planning (when a tracker is configured)
- GitHub/Git skill for branches, commits, PRs, review, merge
- testing skills
- Sentry/debugging skills
- framework/vendor skills, for example Next.js, Strapi, Qlik, PostgreSQL, Docker, etc.
- codebase-specific project skills
- `caveman` / `rtk` / log-compression tools when available

Do not duplicate another skill’s job. Hand off explicitly.

Example:

```txt
Planning is complete. Invoke dev-plan-sync with: title, summary, acceptance criteria, plan, risk notes.
```

---

# Workflow

## Phase 0 — Parse task

Extract:

```txt
subproject:
type:
raw_request:
intent:        # path, when the prompt names an intent/<file>.md
priority:
known constraints:
```

Use `scripts/resolve-task-type.sh <explicit-type-or-alias> <prompt>` for type resolution. A missing type tag is passed as an empty first argument. Store only the resulting canonical value downstream; never use `auto` as a task type.

**Intent route.** When the prompt names an intent file, read it **before entering the worktree** (the file may be uncommitted in the main checkout and therefore invisible inside the worktree). Its `Problem` and `Proposed outcome` become `raw_request`; its `Constraints` and `Open questions` ride along into Spec. The file must read `Status: accepted` — a `draft` intent means the owner has not accepted the work yet: say so and stop unless the user explicitly accepts it in this session. For `feature` and non-trivial `bug`/`hotfix` tasks with no intent file, offer to backfill one from the prompt via `/dev-intent` (scaffold, fill, correct, commit, accept in-session) — the user may decline and keep the prompt as the entry.

**Do not rewrite the raw request.** An LLM prompt-enhancement pass before Scout is not a phase: it spends a model call to invent constraints Scout has not observed, and it silently changes the originator's framing. Copy named files, functions, or signatures already in the prompt onto the task card. Inventing the rest is Scout and Roast. A vague prompt is a Scout finding; the allowed rewrite is Roast `RESHAPE`, which requires a second verdict.

Create a short task card:

```txt
Task: <one sentence>
Subproject: <name or inferred>
Type: <bug|feature|hotfix|chore|refactor|research|docs|test|jira>
Goal: <expected outcome>
Risk: <low|medium|high>
Intent: <path>            # only when one exists
Phase: <roadmap P<n>>     # only when .agent/roadmap.md maps this task
```

Derive `<task-id>` from the normalized subproject, canonical type, and a short kebab-case slug. Before loading a subskill or planning code, create and enter an isolated worktree:

```sh
git worktree add -b agent/<subproject>/<type>-<short-slug> .worktrees/<task-id> HEAD
cd .worktrees/<task-id>
```

If the task branch or worktree already exists, inspect it and reuse it only when it is clearly this task. Refuse to proceed if `pwd` is the main worktree or if `.worktrees/<task-id>` cannot be created, unless this is a declared main-checkout task (below). Check `git status --short` in the isolated worktree and report pre-existing changes before editing.

**Judging an existing branch: never trust the ahead-count.** Where the repo squash-merges its PRs — the common default — a branch whose content is fully on the mainline still reports commits ahead, permanently. `git rev-list --count <main>..<branch>` therefore proves nothing about whether work is unmerged.

Use a **two-dot** diff, and read the direction:

```sh
git diff <main>..<branch> --stat      # empty ⇒ the branch adds nothing <main> lacks
```

**Two dots, not three.** `<main>...<branch>` measures from the merge-base, and a squash-merge does not move the merge-base, so the three-dot form reports fully merged work as outstanding — the very trap this paragraph exists to close. `git cherry` fails the same way for a different reason: it matches patch-ids, and no individual pre-squash commit is patch-identical to the combined squash commit, so every commit on a merged multi-commit branch comes back `+`.

Caveat for the two-dot form: if `<main>` has advanced with unrelated work, that work appears as a reverse-delta. Scope to the files the branch actually touched when the output is noisy:

```sh
git diff <main>..<branch> --stat -- $(git diff --name-only <main>...<branch>)
```

Acting on the count alone deletes real work or preserves dead branches, and both look identical in a status table.

### Main-checkout tasks (the one exception to worktree isolation)

Some work cannot be done or validated in a worktree. Declare a **main-checkout task** when any of these holds, and say which one in the task card:

- **The service under test runs from the main checkout.** A long-lived dev server or systemd unit reads that path; a change verified in a worktree says nothing about the process actually running. Verifying there and reporting "verified live" is a false pass.
- **The work has no branch representation at all** — DNS, edge/WAF configuration, a cloud console, a hosted dashboard. There is nothing to isolate.
- **The task IS worktree maintenance** — reaping abandoned worktrees, resolving stashes. It cannot run from inside one of its own subjects.

A main-checkout task keeps every other guarantee, and adds two:

1. **Protected-branch safety still applies in full.** Create the task branch in the main checkout before any commit. `scripts/protect-branch.sh` is not optional here — it is the only remaining guard.
2. **State the blast radius in the task card, before starting.** No branch will contain the change, so `git checkout` is not a rollback. Write down what a revert actually requires.

Everything else — phases, handoffs, Roast, review — is unchanged.

If the request is ambiguous, make the safest reasonable assumption and continue. Ask a question only if implementation would otherwise be unsafe or impossible.

## Phase 0.1 — Load project memory

Before planning or implementation:

1. check for available memory/project notes
2. load only relevant entries
3. do not re-discover known access/deploy details unless they fail
4. update memory after discovering reusable facts

Look for:

```txt
.agent/memory.md
.agent/roadmap.md
.agent/project-notes.md
AGENTS.md
CLAUDE.md
.cursor/rules
docs/agent-notes.md
```

`.agent/roadmap.md` is the milestone layer: when one of its phases maps to this task, record its
`P<n>` in the task card and treat that phase's closure criteria as background for Spec — never as
a substitute for the task's own contract.

## Phase 1 — Scout

In the isolated worktree, inspect only the relevant subproject, memory, symbols, tests, configuration, and recent task-related diffs. The Scout artifact is limited to:

```txt
Scout:
- Relevant files:
- Observed behavior / reproduction:
- Constraints:
- Unknowns:
```

Do not propose a solution, create tracker tickets, or write code in Scout. Write only `.agent/handoffs/<task-id>/scout.md` with the artifact above.

The Scout handoff must also record a short starter-task critique: prompt quality, evidence of a real unmet need, coordination/tracker state when enabled, relevant memory or continuity signals, and the smallest outcome-aligned scope. Treat tickets and memory as evidence to verify, not as proof that implementation is needed. Do not create or transition tracker work during Scout.

## Phase 2 — Roast Council

Run this anti-sycophancy stress-test against the raw request and Scout artifact. Each persona must name concrete failure modes, not give encouragement.

**Isolate the personas.** Personas that share a window converge: the first writes a finding, the rest echo it. Dispatch each persona against the same pack (task card + scout.md; nothing else) in its own context — a host subagent, or a fresh simulated boundary. When isolation is unavailable, run three sequential passes and keep only each persona's findings block; do not let the second persona read the first's findings.

- **The Contrarian:** identify single points of failure, edge cases, hidden dependencies, and over-engineering. Ask what breaks under load, partial failure, rollback, or unexpected input.
- **The First-Principles Thinker:** strip away 80% of the request. State the smallest outcome that solves the user problem and which proposed pieces are ceremony, duplication, or premature abstraction.
- **The Maintainer:** assess readability, ownership, testing burden, operational cost, and technical debt six months from now.

**Merge is a script, not a fourth persona.** Concatenate the three finding lists, drop duplicates, and apply: `KILL` if any persona says `KILL`; else `RESHAPE` if any says `RESHAPE`; else `GREEN LIGHT`. Required changes are the union of the RESHAPE/KILL lists. Do not ask a model to "reconcile" or "weigh" the three.

Publish exactly one hard verdict before any tracker sync or code planning:

```txt
Roast Council:
- Contrarian:
- First-Principles Thinker:
- Maintainer:
- Verdict: [GREEN LIGHT | RESHAPE | KILL]
- Required changes / kill reason:
```

`KILL` stops the task. `RESHAPE` requires a revised task card and a second Roast Council verdict. Only `GREEN LIGHT` or a subsequently approved `RESHAPE` may advance to Spec. Write `.agent/handoffs/<task-id>/roast.md` and do not let urgency, an existing ticket, or sunk exploration bypass this gate.

## Phase 3 — Spec (acceptance contract)

Turn the approved request into the contract the rest of the pipeline is checked against. Consume
the task card, the Roast verdict with its required changes, and — when the task has an intent
file — its Problem, Proposed outcome, Constraints, and Open questions. Every open question is
answered here or explicitly carried forward as a risk with who must answer; an open question that
silently disappears is a requirements change nobody approved.

Write `.agent/handoffs/<task-id>/spec.md`:

```txt
Spec:
- Outcome: <one sentence, user-value phrased>
- Acceptance criteria:
  1. <observable outcome> — verify: <command|artifact|user>
  2. ...
- Out of scope: <the non-goals Roast cut, plus the intent's own exclusions>
- Open questions: <resolved / carried forward, with who must answer>
- Confirmation: confirmed by user | auto (risk-tier rationale)
```

Criteria discipline is the lane Definition-of-done's: observable outcomes, not "implemented X" —
"X works and a test fails if X is reverted" is the bar. Each criterion names its verify route:
`command` (deterministic exit code), `artifact` (a file, diff, or PR-content check), or `user`
(needs a human walkthrough). The confirmed contract overrides any acceptance-criteria template in
the subskill loaded at Phase 4.

**Confirmation gate (`spec_gate`):**

| `spec_gate` | Behaviour |
|---|---|
| `risk` (default) | Confirm with the user when the task is `feature`/`hotfix`, a medium/high-risk `bug`, or a `refactor` of hotspot files. Low-risk tasks auto-confirm and say so in the artifact. |
| `always` | Present the contract for confirmation before Plan, every task. |
| `never` | Never prompt — the contract is still written and UAT still walks it. |

Present the contract compactly — the criteria list, nothing else — and let the user edit items. A
contract the user changed **is** the contract; proceeding on the pre-edit draft is proceeding on a
dead artifact.

## Phase 4 — Load matching subskill

Load exactly one primary subskill from `subskills/`.

Mapping:

```txt
bug      -> subskills/bug.md
hotfix   -> subskills/bug.md with urgency mode
feature  -> subskills/feature.md
chore    -> subskills/chore.md
refactor -> subskills/refactor.md
research -> subskills/research.md
docs     -> subskills/docs.md
test     -> subskills/test.md
jira     -> subskills/jira.md
```

Do not load every subskill.

## Phase 5 — Plan

Goal: create a minimal plan from the task card, Roast artifact, Spec contract, and targeted Scout evidence before editing. Every acceptance criterion in spec.md must map to a plan step and a verification — a criterion with no step is a silent requirements change: return to Spec instead of shrinking the contract.

Use this order:

1. inspect repo structure for the selected subproject
2. inspect related files only
3. search symbols, routes, tests, configs
4. inspect recent diffs if any
5. reproduce or locate failing behavior if practical
6. identify root cause or implementation path

Token-saving commands:

```sh
git status --short
git diff --stat
rg "<specific-term>" <subproject-or-package>
find <subproject> -maxdepth 3 -type f | sort | head -200
```

If logs are large:

```sh
<command> >/dev/null 2>./.agent/verify.stderr
rg -i "error|fail|fatal|exception|type|lint" ./.agent/verify.stderr | head -120
# Prefer scripts/agent-test.sh; never merge stdout into stderr.
```

Output from this phase should be short:

```txt
Finding:
- Root cause or likely path:
- Files involved:
- Constraints:
- Unknowns:
```

```txt
Plan:
1. Change ...
2. Add/update tests ...
3. Validate with ...
4. Prepare PR ...

Acceptance criteria:
- ...

Risks:
- ...
```

The plan must be specific enough for the tracker and PR description. Include the Roast verdict and its required changes, then write `.agent/handoffs/<task-id>/plan.md`. Tracker handoff is allowed only after this artifact exists and the verdict is `GREEN LIGHT` or approved `RESHAPE`.

After planning, invoke `dev-plan-sync` if a tracker is configured (`use_tracker` / legacy `use_jira`, or a `dev-plan-sync:` / `jira-plan-sync:` block).

Tracker handoff payload:

```txt
Subproject:
Task type:
Title:
Summary:
Acceptance criteria:   # verbatim from spec.md
Intent:                # path, when one exists
Implementation plan:
Risks:
Testing plan:
Links:
```

### Convergence gate (config-gated plan review)

When `plan_review` covers the task (`risk` → high-risk cards, `always` → every task), the plan
gets an independent review before Build:

1. **Reviewer.** The configured `reviewer_cmd` CLI — it receives the pack on stdin (task card,
   roast.md, spec.md, plan.md; nothing else) and prints `CONVERGED` or `REVISE: <concerns, each
   labeled blocker|concern>`; else a host subagent with the same pack; else say no independent
   reviewer is available and run the built-in fallback.
2. **Built-in fallback checklist:** every criterion mapped to a step and a verify command; the
   smallest cut (what could be dropped without touching the outcome); the rollback path; which
   tests prove the changed behavior.
3. **Loop.** Revise the plan on `REVISE` and re-review; maximum 2 rounds. A standing blocker
   concern stops the task with a blocker report — the user decides, not the plan's author.

Record the verdict and round count in plan.md.

## Phase 6 — Build

Implementation rules:

- remain inside `.worktrees/<task-id>`
- never commit or push on protected branches
- keep changes minimal
- avoid unrelated formatting
- prefer small commits if the repo convention supports them
- update tests close to changed code
- update docs only if behavior/API changes
- preserve existing style and architecture
- do not introduce new dependencies unless justified

Branch naming:

```txt
agent/<subproject>/<type>-<short-slug>
```

Commit style:

```txt
<type>(<subproject>): <short summary>
```

Examples:

```txt
fix(download-service): handle trial license zip progress
feat(admin-plugin): expose circular dendrogram release fields
refactor(web): extract customer area API client
```

## Phase 7 — Verify and UAT

Delegate checks to configured local CLI commands or bundled scripts. The command's exit status is authoritative. On success, retain no command output in context. On failure, capture and ingest only filtered `stderr` (for example, lines matching `error|fail|fatal|exception|type|lint`); do not merge `stdout` into the diagnostic stream and do not claim tests passed without an exit code.

Run smallest useful validation first:

```sh
npm test -- --runInBand <specific-test>
npm run test -- <specific-path>
npm run lint -- <specific-path>
npm run typecheck
```

Prefer `scripts/agent-test.sh` or the configured subproject command; use a direct command only when no helper exists. If a check fails, return the unit, not the batch:

```txt
UNIT      <command or criterion>
VERDICT   red
REASON    <what failed>
EVIDENCE  <exit code + filtered stderr, or path:line>
SCOPE     fix this unit only; do not rewrite green units
```

Fix the reported cause inside that scope and rerun the same deterministic command; repeat until it passes or stop after three failed attempts with a blocker report. Do not reopen green checks or rewrite files that were not in the failing unit. Never ask for human review while required checks are failing. Broaden validation only after targeted checks pass or when acceptance criteria require it. Record only:

```txt
Verify:
- Command:
- Exit code:
- Filtered stderr (failure only):
- Scope covered:
```

Write `.agent/handoffs/<task-id>/verify.md` containing the commands, exit codes, and failure-only stderr excerpts. A clean verification handoff contains no stdout.

Then walk the contract — **UAT**. For every acceptance criterion in spec.md, record:

```txt
UAT:
- <criterion> — PASS (evidence: <command + exit code | artifact path | user confirmation>)
- <criterion> — FAIL (<what is missing>)
```

`command`-route criteria must already be green above. `artifact`-route criteria cite the file or
diff that proves them. `user`-route criteria are asked in one compact prompt; when no user is
available, mark them `PENDING` and state that in the PR body. A FAIL blocks the PR: return that
criterion as a unit (unit / verdict / reason / evidence / scope), fix only that unit, and re-run
under the same three-attempt rule, or stop with a Partial result report. Do not rewrite criteria
that already PASS. Append the UAT table to
verify.md — the PR is created only when every criterion is PASS or its exception is stated in it.

Then broaden only if needed.

Before PR:

```sh
git diff --stat
git diff --check
git status --short
```

Self-review checklist:

```txt
- Does the change satisfy acceptance criteria?
- Is the diff minimal?
- Are tests meaningful?
- Are errors handled?
- Are edge cases covered?
- Are logs/secrets safe?
- Are migrations/config changes documented?
```

At the recorded delivery boundary, create or update the PR as draft unless the user requested ready-for-review. An intermediate subtask records verification and returns to its parent instead of creating another PR.

PR body:

```md
## Summary

- ...

## Changes

- ...

## Acceptance

- All criteria PASS | exceptions: ...

## Testing

- [ ] ...

## Risks

- ...

## Intent

- <path> (flipped to shipped on merge) | n/a

## Tracker

- ...
```

## Phase 8 — Santa-loop PR review

Santa-loop means repeated critical review until no important issue remains.

First, check whether any installed skill is suitable for Santa-loop PR review.

Examples include skills named like:

- `santa-loop`
- `everything-claude-code`
- any review skill whose instructions explicitly support repeated PR review loops

If a suitable installed skill exists:

1. Load and follow that skill for the PR review loop.
2. Still respect this skill's safety limits:
   - fix blocker/important issues
   - re-run targeted validation after fixes
   - stop after `max_review_rounds: 3`

If no suitable installed Santa-loop skill exists, inform the user:

```txt
No suitable installed Santa-loop review skill found. Running the built-in simple PR review loop.
```

Then run this built-in loop:

```txt
1. Review the PR as a skeptical reviewer.
2. Categorize findings:
   - blocker
   - important
   - nice-to-have
3. Return each blocker/important finding as a unit (unit / verdict / reason / evidence / scope).
4. Fix only that unit. Do not rewrite green files or already-addressed findings.
5. Re-run targeted validation for the returned unit.
6. Repeat until only nice-to-have issues remain or no issues remain.
```

Maximum:

```txt
max_review_rounds: 3
```

Three corrections of the same unit and the loop stops: the fault is in the plan, not the review.

Use token-saving mode:

- review changed files only
- use `git diff <recorded-pr-base>...HEAD -- <paths>`
- avoid re-reading unchanged files
- summarize findings instead of pasting full diffs

For an independent done-check, dispatch a separate evaluator when tooling allows. Give it only the plan acceptance criteria, changed-file list, diff summary, and verification exit codes. It must return `PASS` or `FAIL` with concrete unmet criteria; it must not rely on the builder agent claim. If independent checks are available (tests, lint, typecheck, docs), run them in parallel and merge only their compact exit-status artifacts.

## Phase 9 — Finalize and merge

Before merge, produce confirmation prompt:

```txt
Ready to merge.

PR:
Branch:
Summary:
Tests:
Acceptance: all PASS | exceptions: <...>
Risks:
Remaining follow-ups:

Confirm merge? [yes/no]
```

Do not merge until the user confirms.

After confirmation:

1. merge PR using repo convention
2. delete branch if convention allows
3. run post-merge checks if cheap
4. when the task came from an intent and landed in the final target: flip its `Status:` to `shipped` and fill its Outcome record (final PR link); collector merges only record integration progress
5. collect follow-up tasks discovered during implementation
6. update the tracker (skip when `use_tracker` / `use_jira` is false or no plan-sync config)
7. produce final report

If the user declines merge, leave PR open and report current status.

## Phase 10 — Teardown

**Mandatory. The task is not done until this runs** — including when the task was abandoned,
declined at Roast, or left with its PR unmerged. It runs **before** the final report, so the
report can state what actually happened to the worktree instead of promising it.

Phase 0 created a worktree. Nothing else removes it. Skipped repeatedly, this is what produces
a repository with a dozen abandoned worktrees, a stash list nobody can attribute, and work
recorded as "code complete, uncommitted" that no longer exists anywhere.

### 1. Account for uncommitted state — before removing anything

```sh
git -C .worktrees/<task-id> status --short
git -C .worktrees/<task-id> stash list
```

Every entry gets one of three dispositions, and **silence is not one of them**:

- **Committed** to the task branch and pushed.
- **Deliberately discarded**, with the reason recorded.
- **Parked**, which requires all three: pushed to a named remote branch, a note in
  `memory_file` saying what it is and what it is waiting for, and a tracker item. A parked
  change that exists only as a local diff is indistinguishable from lost work the moment the
  session ends.

Uncommitted changes are the whole reason this phase exists. Do not let `git worktree remove
--force` be the thing that decides their fate.

### 2. Remove the worktree

```sh
git worktree remove .worktrees/<task-id>      # refuses if dirty — that refusal is the feature
git worktree prune
```

If it refuses, return to step 1. Reach for `--force` only after every change is accounted for.

### 3. Branch disposition

Merged and the convention allows it → delete local and remote. Unmerged → the branch stays,
and the reason is in the report. Never delete an unmerged branch to make a status table look
tidy.

### 4. Release shared claims

If a lane plan is in play, release the merge queue, mark your migration number used, release
any exclusive file claim, and update your lane brief's Status block. Another lane is blocked
on each.

### 5. Record

```txt
Teardown:
- Worktree removed: yes/no (+ why not)
- Uncommitted changes: none | committed <sha> | discarded (<reason>) | parked (<branch> + <note> + <ticket>)
- Stashes: none | resolved (<how>)
- Branch: deleted | kept (<reason>)
- Shared claims released: <queue / migration / files / n/a>
```

Write `.agent/handoffs/<task-id>/teardown.md`. `git worktree list` and `git stash list` should
show nothing attributable to this task afterwards.

## Phase 11 — Final tracker update and small report

Use `dev-plan-sync` when a tracker is configured.

Final tracker payload:

```txt
Status:
PR:
Summary:
Implementation notes:
Testing:
Risks:
Follow-ups:
Suggested next tasks:
```

Final report format:

```txt
Done:
- ...

PR:
- ...

Validated:
- ...

Acceptance:
- all PASS | exceptions: ...

Intent:
- <path> — shipped | n/a

Tracker:
- ...

Teardown:
- worktree removed: yes/no
- uncommitted changes: none | committed | discarded | parked (<where>)

Memory updated:
- yes/no
- details saved:
- details intentionally not saved because secret-sensitive:

Follow-ups:
- ...
```

Keep it short.

---

# Failure Handling

If blocked:

```txt
Blocked:
- What failed:
- Evidence:
- Likely cause:
- What I tried:
- Recommended next step:
```

If tests fail but implementation is likely correct:

```txt
Partial result:
- Implemented:
- Failing validation:
- Failure reason:
- Suggested fix:
```

If context or token budget is tight:

1. stop broad exploration
2. summarize state
3. save plan and exact next command
4. continue with the highest-value remaining step

---

# Security

Never expose secrets from:

- `.env`
- CI logs
- deployment configs
- tokens
- private keys
- tracker / GitHub credentials

If a command prints secrets, redact them immediately and avoid repeating them.

Do not run production-destructive commands unless the user explicitly confirms.


## Optional nested scopes (dev-spine)

For a long Build phase, optionally use the separately installed `dev-spine` skill to track nested, bounded scopes. This adds `.agent/spine/<task-id>.json` inside the existing worktree. Include compact verified results in the normal Build handoff; read the projected context when starting fresh. Do not require dev-spine for routine tasks, and do not replace phase handoffs, gates, verification, branch protections, or Teardown. This is a portable context projection rather than native history replacement.


## Progress presentation

Read [the progress adapter instructions](./references/progress.md) when starting a task.
After worktree selection, initialize or resume `scripts/progress.mjs` with the real task ID.
Record start, completion with evidence, and blockers at every display-phase boundary;
register required checks as pending before verification and update from actual results.
Never infer completion from a finished agent or turn. Use the host's native plan tool
when available (Codex payload: `progress.mjs codex`), otherwise concise text. Claude plugin
installs can render the same state in a native panel; skills-only installs use text.
No Node or unavailable UI means text fallback, not a blocked task. Existing handoffs,
confirmation gates, optional dev-spine, and mandatory Teardown remain authoritative.
