# Dev Task Agent Instructions

**Automatic progress:** installation is the only user setup. When this skill runs,
initialize/resume progress and maintain native plan updates or concise chat updates yourself.
Never ask the user to run progress scripts, open a panel with a command, select a worktree,
or read an operations guide. Read `references/progress.md` for your internal adapter steps.
If runtime or UI support is absent, continue reporting progress in chat automatically.

Use these instructions when the user gives a task in this format:

```txt
[subproject] [type?] <custom prompt>
```

The type tag is optional. Canonical types are `bug`, `feature`, `hotfix`, `chore`, `refactor`, `research`, `docs`, `test`, and `jira`. Approved aliases are `fix|defect` → `bug`, `enhancement|improvement` → `feature`, `maintenance|cleanup` → `chore`, `investigate|exploration|spike` → `research`, `documentation` → `docs`, and `testing|tests` → `test`. `hotfix`, `refactor`, and `jira` have no aliases. `jira` is explicit-only and routes to Jira coordination; it is not inferred from ordinary prompt wording.

A host `UserPromptSubmit` hook may inject a reminder when those `[]` tags are present. That reminder is not a rewrite of the raw request: still read this file (and `SKILL.md`) and run the pipeline. Do not skip Scout / Roast / Spec because the hook already named them.

## Pipeline

```txt
Scout -> Roast -> Spec -> Plan -> Build -> Verify/UAT -> Review/Learn -> Teardown
```

## Core Workflow

1. Parse the tags. When the prompt names `intent/<file>.md`, read it **before entering the worktree** (it may be uncommitted in the main checkout): its Problem/Proposed outcome become the raw request; require `Status: accepted`; for `[feature]`/non-trivial `[bug]`/`[hotfix]` with no intent, offer a `/dev-intent` backfill. `chore`/`docs`/`test`/`research` never require one. Do not rewrite the raw request. Copy named files, functions, or signatures already in the prompt onto the task card; inventing the rest is Scout and Roast.
2. Resolve the type before loading a subskill. Recognized explicit canonical types and aliases always take precedence over inference. When the type tag is omitted, check `urgent`, `production outage`, and `security patch` first, then `failure`, `regression`, `error`, `broken`, `add`, `support`, `introduce`, `rename`, `reorganize`, `simplify`, `document`, `README`, `guide`, `test`, `coverage`, `assertion`, `investigate`, `evaluate`, and `compare`; use `chore` when no signal matches. Use `skills/dev-task/scripts/resolve-task-type.sh` as the deterministic resolver.
3. Load exactly one matching subskill from `subskills/` using the resolved canonical type. Map `hotfix` to `subskills/bug.md` with urgency mode; map every other canonical type to its same-named subskill, including `jira` → `subskills/jira.md`. Do not load every subskill.
4. Read `.agent/state.md`, high-confidence `.agent/memory.md` rules, and `.agent/roadmap.md` (record the matching `P<n>` in the task card) if present.
5. Infer a missing subproject if safe.
6. Critique the starter task before planning: challenge prompt quality, inspect codebase evidence, read the local Jira agenda before any API, search Jira only to fill gaps, and inspect relevant meeting agendas/decision notes. Classify `proceed`, `reframe`, `defer`, or `reject/no change`; never mutate Jira during this check. Roast personas run isolated against the same Scout pack — do not let the second persona read the first's findings. Merge findings with a script: `KILL` if any, else `RESHAPE` if any, else `GREEN LIGHT`.
7. Brainstorm/debug with targeted code search.
8. **Spec:** write `.agent/handoffs/<task-id>/spec.md` — the acceptance contract: observable criteria, each with a verify route (`command`|`artifact`|`user`), the intent's open questions answered or carried. `spec_gate: risk` (default) — confirm with the user for feature/hotfix, medium/high-risk bug, hotspot refactor; `always` — every task; `never` — never. The contract is written and walked regardless.
9. Create a compact plan that reflects the critique and maps **every** acceptance criterion to a step and a verification.
10. **Plan convergence (gated):** when `plan_review` covers the task, have an independent reviewer — `reviewer_cmd` CLI, a host subagent, else the built-in checklist — review plan vs contract; verdict `CONVERGED` or `REVISE`, max 2 rounds; a standing blocker stops the task.
11. Invoke `dev-plan-sync` only if enabled — `use_tracker: true` (legacy `use_jira: true`) in `.agent/config.yml`, or a `dev-plan-sync:` / `jira-plan-sync:` block is present — and only after a `proceed`/`reframe` plan. For pet / personal projects (`use_tracker`/`use_jira: false` or no tracker config), skip all tracker steps (here and step 18).
12. Implement minimal changes.
13. Run targeted validation. A red check returns as a unit (unit / verdict / reason / evidence / scope); fix that unit only. Do not rewrite green units. Three failed corrections of the same unit stop the task.
14. **UAT:** walk every acceptance criterion — PASS with evidence (exit code, artifact, user confirmation) or FAIL. Return a FAIL as a unit; do not rewrite criteria that already PASS. All PASS (or a stated exception) before the PR.
15. Create/update PR at the delivery boundary (body carries the combined Acceptance summary and Intent links). Related subtasks in one repo default to one parent branch/worktree and one PR; children verify without creating PRs or tearing down shared resources. Record owner, branch, PR base, and final target in the card/plan. Separate child reviews may target a collector, followed by one final PR. Follow `SKILL.md`'s delivery-boundary rules: inspect workflow triggers, use explicit bases, and obtain authorization for CI/CD changes; drafts and collectors do not inherently suppress Actions.
16. Run any suitable installed Santa-loop PR review skill up to 3 rounds; if none exists, tell the user and run the built-in simple review loop. Return each blocker as a unit; do not rewrite green files.
17. Ask before merge. Gate on blast radius, not confidence: irreversible work (prod migrations, production-data deletes, money, deploy-gating CI) does not open.
18. After confirmation, merge and update the tracker (skip when `use_tracker`/`use_jira` is false / no tracker config). Collector merges record integration progress only. On final-target delivery, complete delivery-level tracker work and flip linked intents to `shipped` with the final PR link.
19. **Learn:** save reusable operational details to `memory_file`; immediately capture explicit corrections with `dev-learn/scripts/capture-correction.sh`; regenerate `.agent/state.md`; then distill corrections, commands, review findings, workflow patterns, and accepted process improvements into `## Learned conventions`. Tag a row `Lands in: splitter` when it changes how later work is cut; otherwise `Lands in: worker`. Never record secrets. Run `/dev-learn` periodically to distill and propose promoting stable rules into `.agent/config.yml`.
20. **Teardown:** account for every uncommitted change and stash in the task worktree — committed, deliberately discarded, or parked (pushed branch + note + ticket; a local-only diff is lost work). Then `git worktree remove` and `git worktree prune`. Its refusal on a dirty tree is a feature; do not `--force` past it. Delete the branch only if merged. Release any shared claims (merge queue, migration number, file ownership). This runs even when the task was abandoned or its PR never merged.
21. Produce a small final report.

For native stacked PRs, follow `SKILL.md`'s CI guidance: every layer inherits trunk PR workflows. Use per-PR cancellation, never stack-wide cancellation; keep lightweight checks per layer. Top-only expensive checks require a delivery policy preventing untested lower-layer merges because skipped jobs count as success. Preserve required-check names, handle `merge_group` when queues are enabled, and validate each event/layer case before reporting CI support.

## Usage-Limit Rules

Be token-efficient:

- read only relevant files
- prefer search over full-file reads
- summarize command output
- use `git diff --stat` before full diffs
- run targeted tests before full suites
- use `rtk` if installed
- use caveman-style compact internal updates when appropriate

Avoid:

- long explanations
- repeated plans
- whole-repo dumps
- broad test runs before narrowing
- unrelated refactors

## Protected Branch Rule

Never commit or push directly to:

- `main`
- `master`
- `staging`
- `production`
- `prod`
- `release`

Before commit or push:

```sh
git branch --show-current
```

If on a protected branch, create a task branch first:

```sh
git switch -c agent/<subproject>/<type>-<short-slug>
```

## Confirmation Required

Gate on blast radius, not confidence. Ask through the host's structured question tool when attached (`AskUserQuestion` / Cursor `AskQuestion` / Codex `request_user_input`); otherwise lettered options in chat. An empty Codex Default-mode timeout is not a confirmation.

Ask before reversible-but-wide work:

- confirming the acceptance contract when `spec_gate` gates the task
- merging PR
- force-push
- dependency upgrades with broad impact
- deleting files
- non-gating CI changes (optional jobs, comments, non-required checks)

This lane does not open — a human must act:

- production data writes
- migrations against shared/staging/prod
- anything that moves money
- CI that gates deploys (required checks, deploy workflows, production environment gates)

## Project Memory

Read task settings from `.agent/config.yml` under `dev-task:`; fall back to `routine-developer-task:` only when `dev-task:` is absent. Never merge the two blocks.

Before starting, read project memory if present:

```txt
.agent/memory.md
.agent/roadmap.md
.agent/project-notes.md
AGENTS.md
CLAUDE.md
.cursor/rules
```

When reusable operational details are discovered, save them to `.agent/memory.md` or the nearest durable project notes file.

Save:

- SSH user/host/port without secrets
- deploy commands
- server paths
- service names
- log paths
- package manager/version conventions
- tracker project keys
- repo-specific PR rules

Never save:

- passwords
- private keys
- tokens
- API keys
- cookies
- `.env` values

## Branch

```txt
agent/<subproject>/<type>-<short-slug>
```

## Commit

```txt
<type>(<subproject>): <short summary>
```

## PR Body

```md
## Summary

- ...

## Changes

- ...

## Acceptance

- All criteria PASS | exceptions: ...

## Testing

- ...

## Risks

- ...

## Intent

- <path> (flipped to shipped on merge) | n/a

## Tracker

- ...
```

## Final Report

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

Memory updated:
- yes/no
- details saved:

Follow-ups:
- ...
```

## Optional dev-spine integration

Read `.agent/config.yml` at task start. If `dev-spine.enabled` is true, apply `mode`: `manual` only when explicitly requested; `always` for every dev-task; `auto` when complexity is at least `min_complexity` (`low|medium|high`), based on scope, dependencies and expected iterations, not confidence. In the isolated worktree, call installed `dev-spine/scripts/spine.mjs ensure --task TASK --title GOAL --root WORKTREE`; it must reuse any existing state. Use bounded nested scopes in long phases and feed the compact `context` projection to normal phase handoffs. Absent/disabled settings mean the existing workflow is unchanged. Never overwrite existing handoffs or bypass verification, protected branches, confirmation gates, or Teardown. Surface CLI failures rather than silently recreating the tree.


## Progress presentation

Read `references/progress.md` relative to the installed dev-task skill. After worktree
selection, use `scripts/progress.mjs ensure` with the real task ID; on resume inspect
`status` first. Record explicit phase transitions and evidence, blockers, and actual
check results. Register required checks as pending before verification. Use the returned
`codex` payload with the host's `update_plan` tool when attached; adapt to its schema.
Use native running-summary headings only where the host exposes that tool. Otherwise
report concise text. Claude full-plugin installs have a read-only mod panel. Missing
Node/UI falls back to text; malformed state is reported, never overwritten. Progress
never substitutes for handoffs, gates, verification, dev-spine, or Teardown.
