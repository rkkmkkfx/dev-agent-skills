# Jira Subskill

Use for explicit `[jira]` tasks.

## Goal

Coordinate Jira work: create, update, reconcile, or document Jira issues and the local agenda cache. This type is explicit-only; ordinary prompts are not inferred as `jira`. For GitHub or Linear coordination, follow `dev-plan-sync` with that tracker instead of this type.

## Flow

1. Read `.agent/config.yml` and confirm the `dev-plan-sync:` block (legacy `jira-plan-sync:` is accepted when the new header is absent).
2. Read the mapped `<agenda_dir>/<subproject>/agenda.md` before querying Jira (`agenda_dir` defaults to `docs/agenda`; legacy `docs/jira` is still valid).
3. Load and follow the `dev-plan-sync` skill (Jira adapter) for project routing, deduplication, issue types, transitions, and agenda updates.
4. Use Jira `Task` for a standalone coordination item and `Subtask` only under a parent Task; never create an Epic through this workflow.
5. Verify every Jira mutation and reflect it in the local agenda.

## Rules

- Never invent a Jira project key, cloud ID, account ID, or transition ID.
- If configuration or project routing is missing, stop before creating issues and ask for the required project mapping.
- Keep Jira issue creation separate from implementation work unless the request explicitly includes both.
- Do not store credentials or tokens in project memory.

## Report

```txt
Jira project:
Issue type:
Issues created/updated:
Agenda updated:
Validation:
Follow-ups:
```
