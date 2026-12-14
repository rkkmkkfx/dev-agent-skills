# Merge queue — <period>

<!--
  Scaffold for dev-week-plan. THE ONLY MUTABLE SHARED STATE in the plan directory.

  Concurrent sessions coordinate by editing this file. Everything that cannot be
  isolated by a git branch is allocated here, up front, before any lane starts.

  Delete every comment block before writing the real file.
-->

Every lane writes here. No lane merges without holding the queue.
Full contract: [README.md](./README.md)

## How to use

1. Before opening a merge, append a row to **Queue** with your lane, PR, and the UTC time you
   claimed it.
2. Merge. Wait for the deploy or pipeline to go **green**.
3. Move your row to **Landed** with the squash SHA and the run id. Only then may the next lane
   merge.
4. If it fails, say so in your row and stop. Do not let the next lane merge on top of a red
   pipeline — a second merge makes the failure unattributable.

One row in Queue at a time. If a row is there and unresolved, wait.

## Queue (at most one active)

| Lane | PR | Claimed (UTC) | State |
|---|---|---|---|
| _(empty)_ | | | |

## Landed

| Lane | PR | Squash SHA | Run | Verified live |
|---|---|---|---|---|
| _(none yet)_ | | | | |

## Migration numbers

<!-- Delete this section if the repo has no ordered migrations.
     Otherwise: state the current head, then allocate. Two lanes both taking
     "the next number" is the default failure of parallel schema work. -->

Current head: `<NNNN>_<name>.<ext>`. Numbers are allocated here, never chosen at write time.

| Number | Allocated to | Used? |
|---|---|---|
| <NNNN+1> | Lane <X> | not yet |
| <NNNN+2> | Lane <Y> | not yet |
| <NNNN+3> | **spare** — claim by editing this row before use | free |

Need one beyond the last row? Add the row here first, then write the file.

## Shared-file claims

<!-- Files with one exclusive owner for the period, plus any hot file with no owner
     that a lane must claim before editing. -->

| File | Claimed by | Since (UTC) | Released |
|---|---|---|---|
| `<path>` | **Lane <X> — exclusive** | <YYYY-MM-DD> | — |
| `<path>` | _(unclaimed — claim before editing)_ | | |

## Global single-writer resources

<!-- Anything with no branch representation: DNS, edge/WAF config, cloud console,
     a shared staging database, a license server. One holder for the period. -->

| Resource | Holder | Since (UTC) | Note |
|---|---|---|---|
| <resource> | Lane <X> | <YYYY-MM-DD> | <why, and how other lanes request a change> |
