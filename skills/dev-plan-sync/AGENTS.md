# Dev Plan Sync Agent Instructions

Use these instructions to (1) turn an approved implementation plan into tracker tickets and (2) keep a local agenda cache in sync with ticket state.

This skill is **config-driven and tracker-agnostic**. Read the working repo's `.agent/config.yml` (`dev-plan-sync:` block; fall back to `jira-plan-sync:` only when the new header is absent) for tracker kind, identifiers, transition names, project routing, and agenda dir. Hardcode nothing here — if the config is absent, run the `/dev-init` skill (interactive) or scaffold from the `dev-init` skill's `config.example.yml` (discover identifiers via the adapter), or ask the user.

`tracker` is `jira` | `github` | `linear`. Apply that adapter from `SKILL.md`; do not silently switch trackers.

## Core workflow

1. Read `.agent/config.yml` (`dev-plan-sync:` / legacy `jira-plan-sync:`). Missing? Run `/dev-init` or scaffold from the `dev-init` skill's `config.example.yml`.
2. **Read the relevant `<agenda_dir>/<subproject>/agenda.md` before any API call** — it may answer the question or supply the dedup list. Default `docs/agenda`; also accept legacy `docs/jira`.
3. Plan → tickets (only on an approved plan, 3+ items):
   - Route cwd + plan paths → project key(s) via config; SKIP flagged paths.
   - One parent + one child per action item. **No Epics / umbrellas** — reference standing ones from config in the description.
   - Dedup (agenda, then the adapter's open-title query for the last 7 days), then create. Cross-domain → one parent per project, linked both ways.
4. **Update the agenda after every ticket write** (create / To Do→In Progress / →Done / comment) — see the lifecycle table in `SKILL.md`. Bump **Last synced**.
5. Verify the tracker change took (adapter verify), then report keys + browse URLs.

## Lifecycle mirroring

Any tracker state move made while working a ticket (assign-on-start, `To Do → In Progress` on first commit, `→ Done` on release-branch promotion) must be mirrored into the agenda in the same session. The cache is only useful if it never drifts.

## Token discipline

- Read the agenda before the API; the whole point is fewer tracker requests.
- Cache workspace / issue-type / workflow-state ids per session.
- Batch multi-ticket transitions in parallel.
- Keep comments short and link concrete commits/PRs.

## Fallback

No adapter MCP/CLI in the current tool → write the plan to a local file and tell the user to log manually; still update the agenda if one exists. Never guess a cloudId, project key, repo, or team.
