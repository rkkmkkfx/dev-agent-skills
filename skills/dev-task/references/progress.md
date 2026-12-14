# Internal progress adapter reference

This file is for the executing agent and plugin maintainers, not user setup. Installing
the plugin or skill is sufficient. Run all internal commands below yourself as part of
the task. Never ask users to run them or read this file. Report progress automatically
in chat when the native UI is unavailable; do not make installing Node a user prerequisite.

Progress is an optional presentation of the existing workflow, never a replacement for
handoffs, verification, approvals, or Teardown. Requires Node.js 18+. The commands below
use the installed `dev-task` skill directory, not a path relative to the consumer repo.
If Node is unavailable, give the same phase/status in chat and continue normal handoffs.
Surface command errors; do not overwrite or silently recreate corrupt state.

## Record real transitions

After creating or reusing the task worktree, run:

```sh
node <skill-dir>/scripts/progress.mjs ensure --root WORKTREE --task TASK --title 'Goal'
node <skill-dir>/scripts/progress.mjs start --root WORKTREE --task TASK --phase Scout
```

`ensure` preserves existing state. On resume, read `status` before changing anything.
State lives at `.agent/progress/TASK.json` in the task worktree. Use one writer per task;
parallel agents return evidence to the coordinator. Atomic writes and an exclusive lock
prevent partial updates and concurrent writers. After a crash, remove a leftover `.lock`
only after verifying there is no writer. No timestamps or counters measure completion.

Use the exact display phases: `Scout`, `Roast`, `Spec`, `Plan`, `Build`, `Verify/UAT`,
`Review/Learn`, `Teardown`. These group the skill's numbered phases; they do not renumber them.
At each real boundary, complete the old phase with evidence, then start the next:

```sh
node <skill-dir>/scripts/progress.mjs done --root WORKTREE --task TASK --phase Scout --evidence '.agent/handoffs/TASK/scout.md: inspected entry points'
node <skill-dir>/scripts/progress.mjs start --root WORKTREE --task TASK --phase Roast
```

- `block --phase PHASE --reason TEXT`: record a real blocker on the running phase.
- `start --phase PHASE`: resume a blocked phase or explicitly reopen a finished one.
  Reopening a finished phase resets later phases and all recorded checks to pending.
  Prior evidence remains in canonical handoffs; rerun verification before reporting success.
- `skip --phase PHASE --reason TEXT`: record an authorized omission or abandoned phase.
  Skipped is visibly distinct from done; the UI grants no permission to skip workflow gates.
  Teardown cannot be skipped.
- `check --name NAME --status pending|passed|failed [--evidence TEXT]`: upsert an actual
  check result. Register required checks as pending before verification. Passed/failed
  results require command/exit-code or artifact evidence. A retry replaces that named result.
- `done --phase PHASE --evidence TEXT`: only a running phase can complete. Verify/UAT and
  Teardown cannot complete with failed or pending checks. Teardown also requires every
  other phase to be done or explicitly skipped.

The recorder cannot independently prove supplied evidence or know which checks are required.
Never invent results or mark a phase complete because a tool, agent, or turn stopped.
On abandonment, record reasons for unfinished phases and keep Teardown running/blocked
until cleanup is accounted for. Before deleting a worktree, preserve the final status and
cleanup evidence in the normal final handoff/report outside that worktree. The panel does
not promise archival storage after its worktree is removed.

## Related subtasks and collectors

The delivery owner maintains the parent task's progress record. Sequential subtasks in
its shared worktree reuse that record; children return acceptance evidence instead of
initializing competing delivery records or completing the parent's Teardown. Label
checks with the subtask name to avoid overwriting another child's results. Parallel
lanes may record local progress in their own worktrees, but only the owner records the
integrated result. A child or collector merge is not final delivery: retain pending
parent review/cleanup work until the final-target outcome is accounted for.

## Codex adapter

Run `progress.mjs codex --root WORKTREE --task TASK` to produce an `update_plan` payload.
When the host exposes `update_plan`, submit the returned explanation and plan through
that tool after transitions. Do not print JSON and claim the native UI was updated.
Adapt status spelling to the attached tool's schema; the CLI uses `pending`, `in_progress`,
`completed`, while App Server events use `inProgress`. Blocked and skipped reasons remain
in step labels because the native plan has only three statuses.

When `codex_app.update_running_summary` is attached, follow the host's rules for compact
objective headings. It is not a portable plugin API and is not callable by the shell
script. If either tool is absent, use `status` output as a concise chat update. No native
UI method is assumed available just because the host is named Codex.

`agents/openai.yaml` customizes skill discovery metadata, not a live dashboard. MCP Apps
and conversation-panel extensions are a separate integration; this implementation does
not install a server or claim a custom Codex panel. Validate support in the actual target
client before adding that adapter.

## Claude adapter

Full plugin installs load `hooks/progress/register.mjs` through `hooks/hooks.json`.
Use Claude Code 2.1.299 or newer (including the copy embedded in Desktop); mods must be
allowed by the host. The panel uses the documented Mods API, with a compact above-prompt
fallback. It reads progress in the session directory and up to 32 immediate `.worktrees/`
children. It opens automatically when recorded state appears and labels each discovered
task with its worktree, including when multiple tasks are present. There is no progress
slash command to run or worktree-selection step. Closing the pane hides it for this
session. The optional **Live development progress** plugin setting disables the view.
Each location is bounded to 32 entries; work beyond this discovery limit still receives
agent-maintained chat/native-plan updates automatically.

The panel polls recorded state every two seconds. It does not scrape transcripts, store
prompts, approve tools, intercept execution, or send telemetry. Missing/invalid state
clears the previous display rather than showing old progress as current. Data remains
local; do not place secrets in titles, reasons, check names, or evidence. Nested work from
`dev-spine` remains in its existing state and context projection; phase progress does not
initialize or rewrite it. Summarize the current scope in a normal progress update when useful.

Skills-only installs do not install the mod; the CLI and text fallback work independently.
Codex loads `hooks/codex.json`, containing only the shared command hooks. When changing
portable hooks, update both files; `tests/plugin-hooks.py` checks they remain identical.

## Validation

```sh
node --test skills/dev-task/tests/progress.test.mjs
python3 tests/plugin-hooks.py
```

Native plugin validation also runs in CI with Claude Code 2.1.336. Installing from
this marketplace does not require public-directory submission metadata (icon).

The Node tests exercise persistent state and the mod through a mocked host. They do not
prove rendering in the Mac app. In a Claude-enabled environment also run
`claude plugin validate .`, then start a disposable task and check the pane in terminal
and Desktop: phase changes, blocker, failed check, closing the pane, multiple worktrees,
and removal of recorded state. In Codex check both a host with `update_plan` and one
without it. Preserve the normal text workflow on unsupported clients.

References: [Claude Mods](https://code.claude.com/docs/en/plugins/mods/reference),
[Codex App Server](https://learn.chatgpt.com/docs/app-server),
[OpenAI plugin extensions](https://developers.openai.com/plugins/build/extensions).
