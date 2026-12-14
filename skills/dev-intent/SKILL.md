---
name: dev-intent
description: Use when an idea, incident finding, or correction should become a committed intent.md proto-spec that a human accepts into the task pipeline.
---

# dev-intent

Capture the "what and why" once, in the originator's own words, as a committed artifact the next
stage can act on. An idea stops waiting for someone to write it up: it becomes
`intent/<YYYY-MM-DD>-<slug>.md`, a human accepts it, and the accepted file is what
`dev-task` and `dev-week-plan` consume.

The artifact chain this skill is the head of:

```txt
intent.md (here) -> spec.md (task Phase Spec) -> plan.md -> diff + tests -> PR -> new intent.md
```

Each stage reads the previous artifact. The flip of `Status:` is the gate that fires the next
stage — never the agent's opinion.

## The intent home

`intent/` in the repo root, committed like code. One file per idea. Status lifecycle:

```txt
draft -> accepted (HUMAN only) -> shipped (the task, at merge, with evidence)
                     \-> rejected (with a one-line reason)
```

- The agent **never** flips `draft` → `accepted`. Acceptance is a product-owner decision.
- `shipped` is bookkeeping, like the post-merge Jira transition: the executing task flips it and
  fills the Outcome record with the PR link.
- Source of truth: if the tracker (JIRA/GitHub) is the system of record for this change, the intent
  carries `Ticket: <KEY>` and stays a working copy; if the repo is the record, the ticket/PR links
  the file. Never duplicate the full text in both.

## When invoked

1. **Brainstorm with the originator.** Ask what an analyst would ask — scope, affected users,
   constraints, what success looks like, what is deliberately out of scope. No formal language
   required; keep the originator's framing, do not translate it into engineer.
2. **Scaffold the deterministic parts:**

   ```sh
   bash <this-skill>/scripts/new-intent.sh "<title>"
   ```

   writes `intent/<date>-<slug>.md` with the author from git config and a machine-parseable
   `Status: draft` line. `--list` prints the status table of the intent home.
3. **Fill the sections** from the conversation: Problem, Proposed outcome, Affected users and
   systems, Constraints, Open questions. Answer nothing the originator should answer — record it
   as an open question. Remove the template's guidance comments before committing.
4. **The originator corrects** anything you misunderstood. This step is the point of the artifact.
5. **Commit** the corrected draft. Author and timestamp join the record; git history is the audit
   trail.
6. **Accept or reject.** The product owner flips `Status: draft` → `accepted` (or `rejected` plus a
   one-line reason). Say plainly that this flip is theirs, and that an accepted intent becomes
   candidate work. Do not nudge toward acceptance.

## Tiering — who needs an intent

| Task | Intent |
|---|---|
| `feature`, non-trivial `bug`/`hotfix` | **Required** before the task's Spec phase; `dev-task` offers to backfill one from the prompt when missing |
| `chore`, `docs`, `test`, `research` | Optional — the prompt is a fine entry |

## Routing an accepted intent

- To a task: `[<subproject>] [feature] intent/<file>.md` — the file is the raw request.
- To a period plan: `dev-week-plan` Phase 1 reads `intent/` alongside agendas; accepted intents are
  candidate lanes, and their Proposed outcome lines are the closure language.
- `dev-doctor` watches the home: an accepted intent with no linked task or PR for 30+ days is
  stalled; `shipped` without an Outcome record is an unevidenced claim.

## Loop-back

Corrections, review findings, and production incidents that reveal an **unmet need** (not a process
rule — those belong to `dev-learn`'s memory) become a new intent here. `/dev-learn` proposes the
draft when it sees one; the draft starts at `Status: draft` like any other and earns acceptance on
its own.

## Guardrails

- Never accept an intent on the user's behalf.
- No secrets in intent files — they are committed.
- Keep the originator's words; corrections come from the originator.
- An intent records what and why, never how — implementation belongs to the task's Spec and Plan.
