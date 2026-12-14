# Lane <ID> — <Name>

<!--
  Scaffold for dev-week-plan. One lane, one file.

  HARD RULE: this file is read COLD, by a session with no conversation context and
  no memory of the planning discussion. If executing the lane requires knowledge
  that is not on this page or in README.md, the brief has failed. Inline the traps;
  do not cite the ticket where they were learned.

  Delete every comment block before writing the real file.
-->

Shared contract: [README.md](./README.md) · Queue: [MERGE-QUEUE.md](./MERGE-QUEUE.md)

## Status

<!-- The cross-session handoff. The next session reads this, not the transcript. Keep it current. -->

- State: **not started** <!-- not started | in progress | blocked | in review | done -->
- Owner:
- Last update:
- Notes:

## Scope

<!-- The tickets or work items, one line each. If there is a parent with subtasks, table them. -->

| Item | Work |
|---|---|
| <KEY-1> | <one line> |
| <KEY-2> | <one line> |

<!-- If the lane exists as a unit for a reason — same subsystem, shared file, one
      revertible change — say so. It stops a later session from splitting it. -->

## Milestone

<!-- Delete when no .agent/roadmap.md exists. Name the phase this lane advances and
      INLINE its closure criteria — the executing session reads this file cold. -->

Advances **P<n> — <outcome>**.
Phase closure criteria: <criteria inlined here, not linked>.

## Files this lane owns

<!-- Exclusive ownership for the period. Anything owned by another lane is listed as
     off-limits with the lane that holds it, so a collision is refused, not discovered. -->

- `<path>` (<lines> lines)

Owned by another lane, do not edit: `<path>` → Lane <X>. Queue in `MERGE-QUEUE.md` if needed.

## Migration number

<!-- Delete if the lane touches no schema. Otherwise state the PRE-ALLOCATED number.
     Never let a lane pick "the next one" at write time. -->

**<NNNN> is pre-allocated to this lane.** Claim any additional number in `MERGE-QUEUE.md`
before writing the file.

## Handover

<!-- Anything another lane or a cleanup pass is passing in: a stash, an existing worktree,
     a half-finished branch. Name it precisely. -->

## Context that will bite if you miss it

<!-- The highest-value section. Facts that are true, non-obvious, and expensive to rediscover:
       - the second code path nobody remembers (a fix applied to one of two surfaces)
       - an invariant a recent review established, and why collapsing it broke something
       - a title or ticket summary that misdescribes the actual work
       - a measurement that looks authoritative and is not
     Write them as claims, not links. -->

## Constraints

- Independent adversarial review before entering the merge queue.
- One merge at a time; claim `MERGE-QUEUE.md` and wait for a green deploy.
- Live verification only where the service actually runs — not inside a worktree.
- <splitter-tagged rules from memory that apply to this lane, inlined — not cited>
- <lane-specific constraints>

## Definition of done

<!-- Observable outcomes. "Implemented X" is not one; "X works and a test fails if X is
     reverted" is. Include the tracker/agenda update as an explicit item — it is the step
     most often skipped. -->

- <observable outcome, mutation-checked where it is logic>
- Tickets transitioned and the agenda mirrored in the same session.
