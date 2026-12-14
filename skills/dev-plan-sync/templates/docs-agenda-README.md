# Tracker — local agenda cache

> **Purpose:** canonical local snapshot of active tracker work, so agents read these files **before** querying Jira / GitHub / Linear. Cuts request count and token cost.
>
> **Config vs data:** settings (tracker, site, routing, transitions, assignee) live in `.agent/config.yml` under `dev-plan-sync:` (legacy `jira-plan-sync:`). This directory holds only the agenda **cache** (data).
>
> **Rule for agents:** for status/agenda questions, read the relevant `<subproject>/agenda.md` first. Hit the tracker API only to (a) verify a specific ticket before transitioning it, or (b) refresh an agenda file. **After any transition/comment, update the matching row in the same session** (see lifecycle below).

## Subproject → agenda map

| Subproject | Tracker project | Agenda |
|---|---|---|
| `<path/to/subproject>/` | `<KEY>` (+ standing umbrella if any) | [<subproject>/agenda.md](./<subproject>/agenda.md) |

> Add a row + a `<subproject>/agenda.md` when a new subproject accrues tracked work. Keep each agenda scoped to one subproject.

## Agenda lifecycle — keep rows in sync with ticket state

| Tracker event | Agenda edit |
|---|---|
| Ticket **created** (plan-sync) | Add row to the **Open** table, state `To Do` |
| `To Do → In Progress` | Set the row's state to `In Progress` (add it if missing) |
| `→ Done` | Move the row from **Open** to **Done**, add one-line proof (commit SHA / PR #) |
| Comment-only (no state change) | Refresh the row's note (metric, PR link, scope change) |

Always bump the agenda's **Last synced** date on any edit.

## How to refresh an agenda

Use the adapter's open-query from `dev-plan-sync` (`SKILL.md`). Jira example:

```
JQL: project = <KEY> AND statusCategory != Done ORDER BY key ASC
# Epic children (if using a standing Epic): parent = <EPIC-KEY> ORDER BY status DESC, key ASC
```

GitHub: `gh issue list --repo <owner/repo> --state open --json number,title,state,labels`
Linear: team issues not in a completed state (`id, title, state, identifier`).

Large JSON results save to a file — extract with the matching compact command (Jira: `scripts/agenda-sync.sh`). Then reconcile each open ticket against `origin/<default-branch>` (many "To Do" tickets are already shipped-but-not-transitioned) and update the agenda tables.
