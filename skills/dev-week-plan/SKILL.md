---
name: dev-week-plan
description: Use when planning a period of work across a repo or workspace that will be executed by several concurrent agent sessions, producing per-lane briefs and a shared coordination file.
---

# Dev Week Plan

Turn "plan my week" into **executable lanes**: one self-contained brief per lane, plus one
shared coordination file that keeps concurrent sessions from colliding.

The output is designed to be consumed by `dev-task`. Each lane brief is written
so a session that has read *nothing else* can execute it.

The period sits inside a longer horizon when one exists. `.agent/roadmap.md` is the milestone
layer — goal, phases with closure criteria, statuses — and lanes are derived to close its open
phases first. When no roadmap exists the skill plans untracked (a supported mode, exactly like a
repo without a tracker) and offers to bootstrap one at handoff.

## What makes this different from writing a plan

Three things, and they are the whole value:

1. **The cache is verified against reality before it is planned from.** Agendas, tickets and
   memory all record what someone *believed* at write time. A ticket saying "not shipped" and a
   production host serving the shipped thing is the normal case, not the exception.
2. **Lane boundaries come from collision surface, not from topic.** Two tickets that sound
   unrelated but both edit a 2000-line router are one lane. Two that sound related but touch
   disjoint trees are two lanes.
3. **Serialization is written down.** Merge order, migration numbers, exclusive file ownership,
   and any global single-writer resource are allocated **up front**, in a file every lane reads.
   Discovered at merge time instead, they are conflicts.

---

## Config

Read `.agent/config.yml` in the working repo. No block of its own; this skill reuses:

| Key | Use |
|---|---|
| `dev-plan-sync.agenda_dir` (default `docs/agenda`; legacy `docs/jira`) | Where per-subproject agendas live. Read legacy `jira-plan-sync:` when the new header is absent. |
| `dev-plan-sync.routing[]` | Path → tracker project, for the board sweep |
| `dev-task.subprojects` | Valid subproject tags for the generated prompts |
| `dev-task.protected_branches` | Which branches lanes may not commit to |
| `dev-task.memory_file` (default `.agent/memory.md`) | Durable project notes |
| `.agent/roadmap.md` (fixed path — no key) | The milestone layer this plan advances; scaffold: [`templates/roadmap.md`](./templates/roadmap.md) |
| `intent/` (fixed dir — no key) | Accepted intents are candidate work; see `dev-intent` |

Output goes to `docs/plans/<YYYY-MM-DD>-<slug>/` unless the user names a location.

---

## Phase 1 — Gather

Cheapest source first. Stop as soon as you can name the candidate work; do not read whole
repositories.

0. **No tracker configured?** If `.agent/config.yml` has no `dev-plan-sync:` / `jira-plan-sync:` block (or
   `dev-task.use_tracker` / `use_jira` is `false`), skip steps 3 and 5 entirely, plan from memory
   plus repository state, and say so in the report. Untracked projects are a supported mode
   here exactly as they are in `dev-task`. For task configuration, fall back to the legacy
   `routine-developer-task:` block only when `dev-task:` is absent; never merge the two blocks.
1. **Roadmap** — `.agent/roadmap.md` when present. Open phases are the primary candidate work:
   their outcomes are already phrased as goals and their closure criteria as observable evidence.
   Record which phases the period could plausibly advance.
2. **Intents** — `intent/` files with `Status: accepted`. A person already captured what and why
   in their own words; a lane built from an intent links the file.
3. **Agendas** — `<agenda_dir>/*/agenda.md`. These are the cache and the fastest read.
4. **Durable memory** — `memory_file`, plus any external memory store the environment offers.
   **Splitter constraints.** Any `## Learned conventions` row tagged `Lands in: splitter`
   changes how this period is cut — lane boundaries, ownership, or the brief — not only how
   a worker behaves. Pull those rows now. A row tagged `Lands in: worker` (or untagged) is
   for executing sessions and does not reshape the cut.
5. **Board delta** — only what the agendas cannot answer. Prefer a bare count or a
   key-restricted query over a full dump.
6. **Open PRs** — per repo. Age matters: a PR older than a month is a decision, not a task.
7. **Repository state** — `scripts/week-scan.sh` reports worktrees, stashes, stale branches and
   collision hotspots in one pass. `--state` / `--hotspots` select sections (both, or neither,
   gives everything); `--since <days>` widens the staleness and churn window from the default 30.

Record what you did **not** read. A plan that silently skipped a repo reads identical to one
that covered everything.

## Phase 2 — Verify drift

**Do not plan from an unverified cache.** For every item you are about to schedule, ask what
observation would prove the recorded state wrong, then make that observation when it is cheap.

Apply `dev-plan-sync`'s reconcile procedure (steps 3–5: versus code, versus the running
system, versus claimed-but-absent work) to **every item you are about to schedule**, not just
to stale agendas. That skill owns the method, including the caveat that edge protection returns
`403` to scripted user agents and that a `403` is therefore not evidence of an outage.

Two things this context adds on top of it:

- **Cache-only invariants.** Any fact that lives only in the agenda and in nobody's tests is
  worth one cheap check before a whole lane is planned around it.
- **Accepted intents count as cache too.** An accepted intent whose Proposed outcome already
  exists in code or production is a stale claim about a want: verify before scheduling, and when
  the outcome already shipped, flip the intent to `shipped` with evidence instead of planning a
  lane for it.
- **Corrections are published, not just applied.** Write the fix back to the agenda in the same
  session *and* call it out in the plan. Silent correction teaches the next session to trust a
  cache that just failed.

## Phase 3 — Derive lanes

A lane is a unit of work one session can own end to end without coordinating mid-flight.

Choose delivery boundaries separately from lanes. Related subtasks for one outcome in one repo default to one delivery PR, not a PR per task. Record parent/delivery owner, included tasks, branch, PR base, and final target in the plan and lane briefs. Sequential work shares the parent branch; parallel lanes keep isolated worktrees and integrate through the owner, or use child PRs into a collector when separate reviews are needed. Apply `dev-task`'s delivery-boundary rules: inspect workflow triggers, validate the integrated result, and defer shipped status until final-target merge. Drafts and collectors do not inherently avoid CI; workflow changes require authorization.

Native stacks are an alternative for dependent lanes needing separate reviews: record trunk, layer order, and delivery owner, and apply `dev-task`'s native stacked-PR CI guidance. Each layer inherits trunk CI; use per-PR cancellation, keep lightweight checks per layer, and only gate expensive jobs to the top when lower layers cannot ship untested. Account for required checks and merge queues before proposing CI changes.

**Group by collision surface.** `scripts/week-scan.sh --hotspots` ranks files by size and
recent churn. Anything large and central is a boundary: whichever lane needs it most owns it
exclusively for the period, and the others queue. A splitter-tagged constraint that names a
collision or an invariant is a boundary the same way a hotspot file is.

**Do not treat "and then" as an edge.** Serialize two lanes only when one consumes the
other's output or they share a collision surface. If you cannot name the variable or file
that crosses, they are independent nodes a linear script chained, and the wait is waste.

**Then check each lane against the serialization list.** For each of these, decide the owner
now:

| Resource | Why it serializes | Typical decision |
|---|---|---|
| Merge to the mainline | A second merge on a red deploy makes failure unattributable | One at a time, claimed in the queue file |
| Schema migration numbers | Two lanes both taking "the next number" collide by construction | Pre-allocate per lane |
| A large shared file | Textual conflict, guaranteed | One exclusive owner, others queue |
| Global infrastructure state (DNS, edge config, cloud console) | No branch isolates it | One holder for the period |
| The checkout a service runs from | Verification in a worktree proves nothing about it | Reserve for the lane that needs live verification |
| Wall-clock waits (soak, bake, propagation) | Not work; cannot be compressed | Start on day one, schedule around |

**Cap concurrency by review capacity, not by lane count.** Writing is rarely the bottleneck.
Ask the user for the number rather than assuming; four plus a main thread is a common answer.

**Every lane gets an independent review before it merges.** Concurrency multiplies the cost of
a defect that a self-review would have missed; it does not dilute it.

**Map lanes to roadmap phases when a roadmap exists.** Open phases come first in the candidate
list; every lane names the phase it advances and inlines that phase's closure criteria — the
executing session reads the brief cold, so inline them, do not cite the roadmap. A lane with no
phase mapping when a roadmap exists is a finding: either the work is off-roadmap or the roadmap
is stale, and both go in the report.

## Phase 4 — Emit

Write to `docs/plans/<YYYY-MM-DD>-<slug>/`:

| File | From | Contents |
|---|---|---|
| `README.md` | [`templates/week-README.md`](./templates/week-README.md) | Lane index, day grid, serialization rules, environment gotchas, collision hotspots, blocked items, pickup instructions |
| `MERGE-QUEUE.md` | [`templates/MERGE-QUEUE.md`](./templates/MERGE-QUEUE.md) | Merge claims, landed log, migration allocation, shared-file claims, global-resource holder |
| `lane-<id>-<slug>.md` | [`templates/lane.md`](./templates/lane.md) | One per lane |
| `prompts.md` | — | Ready-to-paste tagged invocations, one per lane |

**Each lane file must stand alone.** Scope, owned files, its pre-allocated migration number,
the traps specific to its area, and a definition of done. A lane brief that requires reading
three other documents has failed its only job.

**Inline the traps; do not cite them.** "There are two embed surfaces, both need the fix" beats
a link to the ticket where that was learned. Inline every splitter-tagged constraint that
applies to the lane into its Constraints section — the executing session reads the brief
cold, so the constraint is the brief, not a pointer at `memory.md`.

**Strip the templates' guidance comments.** They are authoring scaffolding, and these files
are read as plain text by another session, not rendered — leftover `<!-- ... -->` blocks arrive
as content. Confirm `grep -c '<!--' <file>` is `0` for every file you emit.

**Every lane file opens with a Status block** — state, owner, last update, notes. That block is
the cross-session handoff; the transcript is not available to the next session.

**When `.agent/roadmap.md` exists**, flip the statuses of the phases this period advances from
`planned` to `in progress`, and add the plan directory to their Evidence column. Moving a phase
to `done` is not a planning act — it requires closure evidence for every criterion and a human
confirming it, and it belongs to the lane that closes the last criterion, not to the planner.

Generated prompts use the tags `dev-task` expects:

```txt
[<subproject>] [<type>] Execute Lane <X> from <plan-dir>/lane-<id>-<slug>.md — read that and
README.md first. <the one constraint most likely to be violated>.
```

Subproject tags must exist in `dev-task.subprojects`, or be omitted so the skill
infers. Task type must be one of `bug feature hotfix chore refactor research docs test jira`.

## Phase 5 — Handoff

Report: lane count, what each covers, which roadmap phases the period advances (or that no
roadmap exists), drift corrections made, decisions the user must make (nothing an agent can
settle), and what was deliberately excluded with the reason.

Persist the plan location to durable memory so a later session can find it without the
transcript.

**When no roadmap exists, offer to bootstrap one** (confirm-gated, never demanded): the goal
from the period's combined outcome, one phase per lane cluster, closure criteria from the lanes'
definitions of done — [`templates/roadmap.md`](./templates/roadmap.md). Declining keeps the
repo untracked; a period plan is complete without a roadmap.

---

## Re-planning mid-period

Re-run against the existing plan directory rather than starting a new one. Read every lane's
Status block first — those record what actually happened. Update in place: the queue file and
the lane files are live state, not a historical artifact.

## Failure modes

- **Concurrency above review capacity.** Work completes and then queues, which looks like
  progress and is not.
- **Lane briefs that assume conversation context.** They will be read cold. Every one of them.
- **Roadmap phases with no lane and no explanation.** An open phase the period ignores is a
  decision; record it as parked with a reason instead of leaving it as silent scope.
- **A learning edge that only teaches the worker.** A constraint that should have reshaped
  the next cut lands in Scout's habits instead; the next period repeats the same wrong split.
- **False edges.** Two lanes chained because the tickets were written in order, not because
  one consumes the other's output. If you cannot name the variable that crosses, there is
  no edge.
