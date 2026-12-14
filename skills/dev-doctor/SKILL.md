---
name: dev-doctor
description: Use when a repository's dev-agent-skills configuration, branch safety, agenda freshness, tracker access, intent/roadmap claims, or local tooling may be unhealthy.
---

# dev-doctor

Diagnose a repo's dev-agent-skills setup. Reports pass/fail per check; fixes nothing without asking.

## When invoked

1. **Run the mechanical checks:** `bash <this-skill>/scripts/doctor.sh` — covers config validity (delegates to `init.sh --validate`), the protected-branch guard, agenda `Last synced` freshness, worktree/stash hygiene, local tooling (`jq`), the milestone layer, and the intent home:
   - **Roadmap (`.agent/roadmap.md`):** an unrecognizable phase status, an empty closure-criteria cell, or a phase marked `done` with no evidence fail the run; a plan directory no roadmap row references is reported.
   - **Intent home (`intent/`):** a missing or malformed `Status:` line and a `shipped` intent without a filled Outcome record fail the run; an `accepted` intent older than 30 days with no ticket and no outcome is reported as stalled.
   Treat its exit codes and labeled output as authoritative; do not recreate checks in the LLM.
2. **Add the checks bash can't do:**
   - **MCP reachability:** if `dev-plan-sync` (or legacy `jira-plan-sync`) is configured, confirm the matching adapter answers — Jira: Atlassian MCP (`getAccessibleAtlassianResources`) and `cloud_id`; GitHub: `gh auth status`; Linear: the Linear MCP.
   - **Config ↔ reality drift:** spot-check that a couple of `routing[]` project keys still exist and that `transitions` names resolve on the configured tracker.
   - **Agenda drift:** if an agenda is stale, offer to run the `dev-plan-sync` **Reconcile** flow.
   - **Milestone audit:** when a roadmap exists, spot-check each `done` phase's closure criteria against its named evidence (is the PR merged? does the test exist?) and each `in progress` phase against its plan lanes. A phase done in the file but not in reality — or the reverse — is reported as drift, never fixed silently: status flips belong to the lane that closes the criterion.
   - **Intent drift:** for an accepted intent, verify the Proposed outcome is not already shipped in code or production before it gets scheduled. If it is, report it and offer the flip to `shipped` with evidence (confirm-gated) — do not flip silently.
3. **Report** a short checklist (✓/✗/i) and, for each ✗, the one concrete fix (e.g. "run `/dev-init`", "branch off `main`", "reconcile agenda", "re-plan with dev-week-plan", "accept or reject the intent in `/dev-intent`"). Apply fixes only on user confirmation.

### Evidence discipline

Checks belong in local CLI tools/scripts. A clean check contributes only its exit status and one-line label to context. When a check fails, ingest only the script's filtered `stderr` excerpt; never combine `stdout` and `stderr`, paste full logs, or infer a pass from missing output. MCP checks likewise return compact status facts, not raw responses. This keeps diagnosis deterministic and prevents hallucinated test results.

## Not a fixer

`/dev-doctor` diagnoses. It routes you to `/dev-init` (config), the `dev-plan-sync` reconcile step (agenda), a `dev-week-plan` re-plan (roadmap/lane drift), or `/dev-intent` (intent lifecycle) — it doesn't silently mutate config, tracker tickets, roadmap statuses, or intent files.
