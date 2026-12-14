# Dev Week Plan Agent Instructions

Use these instructions when the user asks to plan a period of work ("plan my week") for execution by several concurrent agent sessions.

## Workflow

Native stacks suit dependent lanes needing separate reviews, not automatic CI savings. Record trunk, layer order, and delivery owner; apply `dev-task`'s native stacked-PR CI guidance, including per-PR cancellation, safe expensive-job gating, required checks, and merge queues.

Choose delivery boundaries separately from lanes: related subtasks for one outcome in one repo default to one PR. Record the parent/delivery owner, included tasks, branch, PR base, and final target in the plan and briefs. Use `dev-task`'s delivery-boundary rules for collector PRs, workflow-trigger inspection, integrated validation, and shipped status only after final-target merge. Children must not tear down shared parent resources.

1. **Gather** — cheapest source first, and record what you did *not* read:
   - `.agent/roadmap.md` open phases (the milestone layer; primary candidate work), then `intent/` files with `Status: accepted`.
   - Agendas (`<agenda_dir>/*/agenda.md`), durable memory, board delta (only what agendas cannot answer), open PRs (older than a month = a decision, not a task), and `scripts/week-scan.sh` repository state (`--state` / `--hotspots`, `--since <days>`).
   - `Lands in: splitter` rows from `## Learned conventions` are cut constraints: they reshape lane boundaries or briefs. `worker` / untagged rows do not.
   - No tracker configured (no `dev-plan-sync:` / `jira-plan-sync:` block, or `use_tracker`/`use_jira: false`) → skip agenda/board steps, plan from memory + repository state, and say so in the report.
2. **Verify drift** — never plan from an unverified cache. Apply `dev-plan-sync`'s reconcile procedure (versus code, versus the running system, versus claimed-but-absent work) to every item about to be scheduled. An accepted intent whose Proposed outcome already shipped flips to `shipped` with evidence — it does not get a lane.
3. **Derive lanes** by collision surface (`week-scan.sh --hotspots`), not by topic. A splitter-tagged constraint that names a collision or invariant is a boundary the same way. Do not treat "and then" as an edge: serialize only when one lane consumes the other's output or they share a collision surface. Check each lane against the serialization list: merge order, pre-allocated migration numbers, exclusive shared-file ownership, global single-writer resources, the live-verification checkout, wall-clock waits. Cap concurrency by review capacity — ask the user, don't assume. When a roadmap exists, every lane names the phase it advances and **inlines** that phase's closure criteria; a lane with no phase mapping is a finding, not a footnote.
4. **Emit** to `docs/plans/<YYYY-MM-DD>-<slug>/`: `README.md` (lane index, day grid, serialization rules, environment gotchas, hotspots, blocked items), `MERGE-QUEUE.md` (merge claims, landed log, migration allocation, shared-file claims), one self-contained `lane-<id>-<slug>.md` per lane (Status block first — it is the cross-session handoff), and `prompts.md` with tagged invocations. Inline every splitter-tagged constraint that applies to a lane into that brief's Constraints — do not cite `memory.md`. Strip every template comment (`grep -c '<!--'` must be 0). Flip the roadmap phases this period advances to `in progress` and reference the plan dir in their Evidence column — moving a phase to `done` is never a planning act (it requires closure evidence and a human confirmation).
5. **Handoff**: report lane count, phase coverage, drift corrections, user-only decisions, and deliberate exclusions with reasons. Persist the plan location to durable memory. When no roadmap exists, **offer** to bootstrap one from the period's lanes (confirm-gated, never demanded) — `templates/roadmap.md`.

## Rules

- A lane brief is read COLD by a session with no other context: inline the traps, do not cite tickets; every brief stands alone.
- Generated prompts use `dev-task` tags: `[<subproject>] [<type>] Execute Lane <X> from <plan-dir>/lane-<id>-<slug>.md — read that and README.md first. <the one constraint most likely to be violated>.`
- Read task configuration from `dev-task:`, falling back to `routine-developer-task:` only when `dev-task:` is absent; never merge the blocks.
- Re-plan in place: read every lane's Status block first; the queue file and lane files are live state, not history.
- Concurrency above review capacity is the top failure mode: work completes, queues for review, and looks like progress while it is not.
