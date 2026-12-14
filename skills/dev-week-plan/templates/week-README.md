# <period> — lane plan

<!--
  Scaffold for dev-week-plan. The index and the shared contract.

  A session picking up a lane reads THIS file and ONE lane file. That is the whole
  brief. Anything a lane needs that is not lane-specific belongs here.

  Delete every comment block before writing the real file.
-->

Each lane below has its own file, written to be picked up by a **separate session that has
read nothing else**.

<!-- If the plan is also stored in an external memory system, name the record here so a
     later session can find it without the transcript. -->

## Lanes

| Lane | File | Repo | Concurrency |
|---|---|---|---|
| <ID> — <Name> | [lane-<id>-<slug>.md](./lane-<id>-<slug>.md) | <repo> | <when it runs / what blocks it> |

<!-- State the agreed concurrency and who decided it. Cap by review capacity, not by
     how many lanes you can name. -->

Merge coordination: [MERGE-QUEUE.md](./MERGE-QUEUE.md) — claim the queue before merging.

## Milestone

<!-- Delete when no .agent/roadmap.md exists. Which phases this period advances, which are
      parked and why, and where each phase's closure evidence lands. -->

| Phase | This period | Note |
|---|---|---|
| P<n> | advances | <what evidence closes it> |
| P<m> | parked | <why> |

## Grid

| Day | <Lane> | <Lane> | <Lane> |
|---|---|---|---|
| <day> | | | |

<!-- Put wall-clock waits (soak, bake, DNS propagation) on the grid explicitly, with the
     day they must START. They are not work and cannot be compressed. -->

## Serialization rules

<!-- The predicted failure modes for THIS period, not generic advice. Keep the list short
     enough that every lane actually reads it. -->

1. **One merge at a time.** The pipeline must go green before the next merge starts;
   concurrent merges make a failure unattributable. Claim the queue in
   [MERGE-QUEUE.md](./MERGE-QUEUE.md).
2. **Live verification happens only where the service runs.** Verifying inside a worktree
   proves nothing about a service running from a different checkout.
3. **Migration numbers are pre-allocated**, never chosen at write time. See the queue file.
4. **Global single-writer resources have one holder** for the period — no branch isolates
   DNS, edge config, or a cloud console.
5. **Every lane gets an independent review before the merge queue.** Concurrency multiplies
   the cost of a defect a self-review would miss.

## Environment facts every lane needs

<!-- Things that will waste an hour each if rediscovered per lane: edge protection that
     403s scripted user agents, which linter the repo uses, nested repos, an auth gate on
     an admin surface that also blocks localhost. -->

## Collision hotspots

<!-- From `week-scan.sh --hotspots`. Size and churn, with the owner for the period. -->

| File | Lines | Owner |
|---|---|---|
| `<path>` | <n> | **Lane <X>, exclusively.** Others queue. |

<!-- If a file is the structural reason concurrency is capped, say so, and say whether
     splitting it is scheduled. -->

## Blocked — needs a human

<!-- Decisions no agent can settle: reversals of a previous ruling, product calls,
     anything needing an owner's judgement. Name the artifact that is parked. -->

## Not parallelizable

<!-- Wall-clock waits, manual walkthroughs, product decisions. -->

## Picking up a lane in a fresh session

1. Read this file and your lane file.
2. Check `MERGE-QUEUE.md` for who holds the queue and which allocations are gone.
3. Work in a dedicated worktree. Do not work in the main checkout unless your lane
   explicitly owns it.
4. Update the **Status** block at the top of your lane file as you go — that block is how
   the next session learns what happened.
5. Mirror every tracker transition into the agenda cache in the same session.
