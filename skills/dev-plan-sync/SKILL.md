---
name: dev-plan-sync
description: Use when an approved multi-step implementation plan must be synchronized with a configured issue tracker (Jira, GitHub, Linear, or another adapter) while keeping a local agenda cache.
---

# Dev Plan Sync + Agenda Cache

Two jobs, one skill, any configured tracker:

1. **Plan → tickets.** When an implementation plan is approved, create one parent ticket with one child ticket per action item (never an Epic / equivalent umbrella).
2. **Agenda cache.** Keep a local snapshot of active work that agents read **before** querying the tracker and update **after** every ticket write (create / transition / comment). This cuts API requests and survives across sessions.

**This skill is config-driven, repo-agnostic, and tracker-agnostic.** It hardcodes no project keys, workspace ids, or routing. Settings live in the working repo's `.agent/config.yml` under the `dev-plan-sync:` key (legacy `jira-plan-sync:` is still read when the new header is absent; never merge the two). The agenda directory holds only the *cache* (data). If config is missing, run the init command or ask the user.

The workflow below is written in tracker-neutral language. Apply the **adapter** for `tracker` when talking to the board.

---

## Config: `.agent/config.yml` → `dev-plan-sync:`

Before any tracker work, read `.agent/config.yml` in the working repo. Prefer `dev-plan-sync:`; fall back to `jira-plan-sync:` only when the new header is absent. The block provides:

- **Tracker:** `tracker` — `jira` · `github` · `linear` (default `jira`). Same plan→tickets + agenda mechanics; only the API/CLI changes.
- **Shared facts:** `site`, `link_pattern`, `assignee.{name,account_id}`. Jira also uses `cloud_id`. GitHub may use `owner` / `repo`. Linear may use `workspace` / `team`.
- **Transitions (by NAME):** `transitions.{todo,in_progress,done}` are status **names** (e.g. `"In Progress"`). Workflow ids differ per project/team, so resolve them live and match by name — never hardcode a Jira transition id. (A numeric value in config is treated as a literal id override for odd workflows.)
- **Behaviour:** `dedup_window_days`, `create_epics` (keep false), `agenda_dir`.
- **Routing:** `routing[]` — `{ path: <glob>, project: <KEY>, epic: <KEY?> }`; first matching glob wins; `project: SKIP`/null → skip. `project` is the tracker project: a Jira key, a GitHub `owner/repo` (or repo-local project), or a Linear team key.

The `agenda_dir` (default `docs/agenda/`; legacy default `docs/jira/` is still scanned) holds one `<subproject>/agenda.md` per tracked subproject plus a `README.md` index (map + lifecycle). That is **data**, not config. Validate the config with `bash <dev-init>/scripts/init.sh --validate`.

If `.agent/config.yml` is missing or lacks a `dev-plan-sync:` / `jira-plan-sync:` block: run the **`/dev-init`** skill (interactive menu) to generate it, or scaffold from the `dev-init` skill's `config.example.yml` + this skill's `templates/`. Discover live identifiers via the adapter (never invent a project key, cloudId, repo, or team).

---

## Vocabulary

| Neutral term | Jira | GitHub Issues | Linear |
|---|---|---|---|
| Ticket / issue | Issue | Issue | Issue |
| Parent | Task | Issue | Issue |
| Child | Subtask | Sub-issue (else a linked issue) | Sub-issue |
| Project | Project key | `owner/repo` | Team key |
| Standing umbrella | Epic (reference only) | Milestone / parent issue | Project / parent issue |
| Browse URL | `https://<site>/browse/<KEY>` | `https://<host>/<owner>/<repo>/issues/<N>` | `https://linear.app/<workspace>/issue/<ID>` |
| Open query | JQL `statusCategory != Done` | `gh issue list --state open` | team issues not in completed state |

---

## Job 1 — Plan → tickets

### Required phase boundary

Consume only the compact Plan artifact from `dev-task`. It must include a completed Roast Council verdict of `GREEN LIGHT` or an explicitly approved `RESHAPE`. Never create or update tickets from Scout notes, raw conversation, or an unreviewed plan. If the verdict is absent, stop and return the plan to Roast.

### When it fires

Fire when ALL hold:

1. A concrete plan with **3+ actionable items** was just approved.
2. The plan touches **real code or infra** (not pure exploration).
3. The user has not said "no tickets" / "skip tickets" / "no JIRA" / "no tracker".
4. No open parent with the same title exists in the target project in the last 7 days (dedup — check the agenda first, then the tracker).

Trigger sources: `ExitPlanMode` succeeded · a plan file written to `.claude-octopus/{quick,summaries}/*.md` or `.claude/plan/*.md` · the user explicitly asks to log a plan.

**Do not fire** for exploratory sessions, plans with < 3 items, or when the user opts out.

### Steps

1. **Detect the plan** — from the `ExitPlanMode` input, the plan file, the latest `TodoWrite`, or the user's message. Quote it back before creating tickets.
2. **Determine project(s)** — read the `dev-plan-sync.routing` list (or legacy `jira-plan-sync.routing`) in `.agent/config.yml`; match cwd + any paths mentioned in the plan (first matching glob wins). SKIP flagged paths. No match → ask the user.
3. **Decompose** — parent (`<Verb> <Object>` title, ≤ 80 chars; description = full plan + cwd + link to any standing umbrella named in config) + one child per concrete action item. Skip "review/discuss/decide" unless they are real deliverables.
4. **Intent linkage** — when the plan originates from an accepted `intent/<file>.md`, record the intent path in the parent description and mirror it in the agenda row's note. One system is the source of truth: if the tracker is the record, the intent file carries the ticket key in its `Ticket:` line; if the repo is the record, the ticket links the file. Never duplicate the full text in both.
5. **Cross-domain split** — if the plan spans projects: one parent per project with only its children, linked both ways; note the cross-link in each description.
6. **Create via the adapter** (read ids from config; only call the API when the agenda can't answer). See **Adapters**.
7. **Report** — parent key(s), child counts, skipped paths, browse URLs from `link_pattern`.
8. **Update the agenda** — see Job 2. This is required, not optional.

**Auto-mode safety:** even when hook-fired, print the plan→tickets mapping before creating anything. < 3 items must not auto-create.

---

## Adapters

Use exactly one adapter, matching `tracker`. If the tool for that adapter is missing, use the **Fallback** — do not silently switch trackers.

### Jira (`tracker: jira`)

Discover `cloud_id` / projects via `getAccessibleAtlassianResources` + `getVisibleJiraProjects`. Never invent them.

- Dedup: `searchJiraIssuesUsingJql` `project = <KEY> AND summary ~ "<title>" AND created >= -7d AND statusCategory != Done`.
- Types: `getJiraProjectIssueTypesMetadata` for Task/Subtask ids (cache per session).
- Create: `createJiraIssue` parent Task (`Task`), then each Subtask (`Subtask`, `parent` = Task key).
- Cross-domain: `createIssueLink` (`Relates`).
- Transitions: `getTransitionsForJiraIssue`, match `transitions.*` by **name**.
- Verify: `searchJiraIssuesUsingJql key=<KEY>` or `GET /issue/<KEY>`.
- Reconcile pull: `project = <KEY> AND statusCategory != Done ORDER BY key` (fields `summary,status,issuetype`; extract with `jq`, see `scripts/agenda-sync.sh`).

### GitHub (`tracker: github`)

Prefer the GitHub MCP when attached; otherwise `gh`. Confirm `gh auth status` (or the MCP equivalent) before writing. `routing[].project` is `owner/repo` unless `owner` / `repo` are set at the block root.

- Dedup: `gh issue list --repo <owner/repo> --state open --search "<title> in:title"` (and created within `dedup_window_days`).
- Create: parent `gh issue create --repo … --title … --body …`; children as sub-issues when the host supports them, otherwise linked issues whose body names the parent (`Parent: #<N>`).
- Cross-domain: each issue body links the sibling URL.
- Transitions: open → optional configured `in_progress` label → closed (`gh issue close`) for `done`.
- Verify: `gh issue view <N> --repo <owner/repo> --json number,title,state`.
- Reconcile pull: `gh issue list --repo <owner/repo> --state open --limit 100 --json number,title,state,labels`.

### Linear (`tracker: linear`)

Use the Linear MCP when attached. `routing[].project` is the team key unless `team` is set at the block root.

- Dedup: list team issues with the same title created within `dedup_window_days` that are not in a completed state.
- Create: parent issue, then sub-issues (`parentId` = parent).
- Cross-domain: each description links the sibling identifier.
- Transitions: resolve workflow states by **name** from `transitions.*`.
- Verify: fetch the issue by id after every write.
- Reconcile pull: open (non-completed) issues for the team; keep the field set small (`id, title, state, identifier`).

---

## Job 2 — Agenda cache (read before API, write after every mutation)

The agenda under `agenda_dir` is the canonical offline snapshot. Keep it in lockstep with the tracker.

### Read first

For any status/agenda question, read `<agenda_dir>/<subproject>/agenda.md` **before** calling the API. Only hit the API to (a) verify a specific ticket before transitioning it, or (b) refresh a stale agenda.

### Write after every ticket event

Map cwd → subproject via the config, then edit `<agenda_dir>/<subproject>/agenda.md`:

| Tracker event | Agenda edit |
|---|---|
| Ticket **created** (Job 1) | Add row to the **Open** table, state `To Do` |
| `To Do → In Progress` | Set the row's state to `In Progress` (add it if missing) |
| `→ Done` | Move the row from **Open** to **Done**, with one-line proof (commit SHA / PR #) |
| Comment-only (no state change) | Refresh the row's note (metric, PR link, scope change) |

Always bump the agenda's **Last synced** date. If no agenda exists for the subproject, create it from `templates/agenda.md` and add a map row to `<agenda_dir>/README.md` (from `templates/docs-agenda-README.md`).

> This mirrors the lifecycle transitions performed while working a ticket (assign-on-start, To Do→In Progress→Done on milestones), not just plan-sync creation. Any tracker write → agenda write, same session.

### Verify

After a transition/comment, confirm the change took (adapter verify) before reporting done — then reflect the confirmed state in the agenda.

### Reconcile (pull) + staleness

The agenda mirrors *writes*; it can still drift (tickets moved in the tracker UI, work shipped without transitioning). Reconcile periodically — and always before trusting the cache for a decision:

1. **Staleness check:** if the agenda's **Last synced** is older than ~7 days (or the user asks), refresh before relying on it.
2. **Pull:** for each routed project, run the adapter's reconcile query. Extract a compact TSV — do not load raw payloads into context.
3. **Reconcile vs code:** a "To Do" ticket whose work is already on the default branch is *stale-done* → verify with `git`/`git log --grep`, then transition it to Done and move its agenda row (with commit/PR proof). This is the sweep the agenda exists to make cheap.
4. **Reconcile vs the running system.** Git answers "was it written", never "is it live". A cutover, a migration, an infrastructure flip or a deploy-gated change can be finished in production while both the ticket and the agenda still call it pending — and step 3 will not catch that row. For every row asserting something about a deployed system, make the one cheap observation that settles it: fetch the hostname and identify which build answers, check the deployed image tag, query the health endpoint. Rows like these routinely stay wrong for a week, because nobody re-reads a cache they wrote themselves.
   - **Edge protection distorts the probe.** A bot-management or WAF rule commonly returns `403` to a scripted user agent. That is the edge, not an outage, and reading it as one inverts the conclusion. Send a realistic user agent, and record the behaviour in the agenda so the next reader need not re-derive it.
5. **Reconcile vs claimed-but-absent work.** A note reading "complete but uncommitted on branch X" is a claim, not a state. Verify the branch, its commits, **and** the files it names — `git log --all -- '<path>'` costs nothing. If any of the three is missing, the work is *lost*, not pending; rewrite the row to say so instead of carrying it forward as nearly-done. Carrying it forward is how a lost module stays on a plan for weeks.
6. Rewrite the agenda tables from the reconciled set; bump **Last synced**.

> **Never reconcile a count from a label or a summary filter.** Both under-report silently: a
> label is only present on tickets somebody remembered to tag, and a summary match misses every
> ticket not named after the thing. A reconcile driven by either concludes that most of the
> agenda was closed, and "correcting" the agenda from that conclusion destroys the audited set.
> Where the subproject boundary is not encoded in tracker metadata — the normal case — **the
> agenda table is the only record of it**. Verify the keys you already hold by key, then sweep
> the honest superset (adapter open-query) by hand for anything new.

---

## Multi-agent / multi-tool

Installed via `npx skills add ... --agent '*'`, this single `SKILL.md` (+ `AGENTS.md`) is the source for Claude Code, Codex, Cursor, and Gemini — no hand-maintained per-tool mirrors. If the current host lacks the adapter's MCP/CLI, fall back: write the plan to a local file (`.claude/session-plan.md` or equivalent) and tell the user to log manually; still update the agenda cache if one exists.

## Failure modes

- **No `.agent/config.yml`:** run `/dev-init` (or scaffold from the `dev-init` skill's `config.example.yml`, discovering identifiers live) or ask the user; never guess project keys, cloudId, repo, or team.
- **Project / team / repo doesn't exist:** tell the user, save the plan locally, exit.
- **MCP/API/CLI permission error:** report which call failed; do not silently swallow.
- **Multiple matching open parents:** ask which to extend vs. create new.

## Notes

- **No umbrellas.** Parent + children only. Standing Epics / milestones / Linear projects are referenced in descriptions, never created by this skill (`create_epics: false`).
- **Idempotency:** agenda-then-tracker dedup before creating.
- **Keep config out of this skill.** Routing, operator id, standing-umbrella keys → the repo's `.agent/config.yml`. `agenda_dir` is agenda data only.
- **Learn.** When routing a plan reveals a stable path→project mapping not yet in config, or a transition-name that had to be corrected, note it in `.agent/memory.md` → `## Learned conventions`; `/dev-learn` can promote it into `routing[]` / `transitions`.
- **Legacy.** `jira-plan-sync:` and `use_jira` still work. New writes use `dev-plan-sync:` and `use_tracker`.
