# Dev Intent Agent Instructions

Use these instructions when the user asks to capture an idea as an intent, mentions `/dev-intent`, or says "write this up as an intent".

## The intent home

- `intent/` in the repo root, committed like code. One file per idea: `intent/<YYYY-MM-DD>-<slug>.md`.
- Status lifecycle: `draft -> accepted -> shipped | rejected`.
- **The agent never flips `draft` → `accepted`.** Acceptance is the product owner's decision; your verdict is input to it, not the decision.
- `shipped` is flipped by the executing task at merge, recording the PR in the Outcome record. A human's rejection carries a one-line reason.

## Workflow

1. **Brainstorm with the originator** — scope, affected users, constraints, what success looks like, what is out of scope. Ask what an analyst would ask; keep the originator's framing, do not translate it into engineer-speak.
2. **Scaffold deterministically:**

   ```sh
   bash <dev-intent-skill-dir>/scripts/new-intent.sh "<title>"
   ```

   writes `intent/<date>-<slug>.md` with the author from git config and a machine-parseable `Status: draft`. `--list` prints the status table of the home.
3. **Fill the sections** from the conversation: Problem, Proposed outcome, Affected users and systems, Constraints, Open questions. Questions the originator should answer stay open questions — record, do not resolve. Remove the template's guidance comments before committing.
4. **The originator corrects** anything you misunderstood. This step is the point of the artifact.
5. **Commit.** Author and timestamp join the record; git history is the audit trail.
6. **Accept or reject.** Say plainly the `Status` flip is the product owner's. Do not nudge toward acceptance. An accepted intent is candidate work: it feeds `dev-week-plan` lanes and `dev-task` runs as `[<subproject>] [<type>] intent/<file>.md`.

## Tiering

| Task | Intent |
|---|---|
| `feature`, non-trivial `bug`/`hotfix` | Required before the task's Spec phase; the task offers to backfill via these instructions when missing |
| `chore`, `docs`, `test`, `research` | Optional — the prompt is a fine entry |

## Loop-back

A correction, review finding, or incident that reveals an **unmet product need** (not a process rule — those belong to `dev-learn`'s memory) becomes a new intent draft here. The draft starts at `Status: draft` and earns acceptance on its own.

## Guardrails

- No secrets in intent files — they are committed.
- An intent records what and why, never how — implementation belongs to the task's Spec and Plan.
- Source of truth: if the tracker is the record, the intent carries `Ticket: <KEY>`; if the repo is the record, the ticket/PR links the file. Never duplicate the full text in both.
