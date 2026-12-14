---
name: dev-learn
description: Use after PR review and user confirmation when repository behavior, review outcomes, or corrections should become durable project knowledge.
---

# dev-learn

## Continuity files

Project continuity lives in the active repository's `.agent/` directory:

- `.agent/state.md` is the short handoff for goals, blockers, decisions, and next action.
- `.agent/memory.md` contains distilled, high-confidence conventions; Scout loads its non-superseded rules.
- `.agent/corrections.jsonl` is the append-only feed for explicit user corrections.
- `.agent/observations.jsonl` is raw mechanical input, not startup context.
- `.agent/roadmap.md` is the milestone layer above a period plan — goal, phases, closure criteria; `dev-week-plan` creates it, lanes and audits keep its statuses honest.
- `intent/` holds proto-specs awaiting work (see `dev-intent`); a correction that reveals an unmet need routes there, not into memory.

Use the bundled state/correction capture scripts when available. Keep all feeds compact and secret-free. Current user instructions override learned rules.

Turn observed development behavior into durable rules. Two halves:

- **Capture** happens continuously — the routine/jira skills' final **Learn** step appends observations to `.agent/memory.md` → `## Learned conventions`.
- **Distill + promote** is this skill: compact those observations, raise confidence on repeats, and offer to harden stable rules into `.agent/config.yml`.

## What counts as a signal (capture)

At the end of a task, record any of these as a row in `## Learned conventions` (rule · evidence · confidence · last-seen · lands-in). If a rule already exists, bump its confidence and last-seen instead of duplicating. Keep each row concise and reusable by Scout:

```txt
- Rule: <one actionable convention>
  Evidence: <PR, commit, review finding, or command>
  Confidence: <1-5>
  Last seen: <YYYY-MM-DD>
  Lands in: splitter | worker
```

`Lands in` is the learning edge. The correction edge (Verify / Santa-loop) fixes the run you are in. This field fixes later runs:

- **`splitter`** — the rule changes how work is cut: blast radius, file ownership, an invariant the next brief must carry. `dev-week-plan` inlines it into affected lane briefs. Example: accepted "utils slice ported, green on first pass" derives "adapters preserve keyword args exactly" and lands in the splitter's brief, not the worker's instructions.
- **`worker`** — the rule changes how a unit is executed (a test command, a commit style). Scout reloads it. This is the default when the tag is omitted, so existing tables stay valid.

A verdict that does not change what runs next is a report. Any failure you do not turn into a constraint, you will meet again.

- **Corrections** — the user edited your plan/commit/branch/PR. The diff is the rule ("scope = subproject", "squash only").
- **Repeated commands** — the same test/lint/build/typecheck invocation each task.
- **Review findings** — a recurring class flagged by the PR review loop → a "watch for X" rule.
- **Explicit rejections** — "no, we use Y" → high confidence immediately.
- **Merge / branch / ticket patterns** — base branch, branch naming, how tickets actually transition.
- **Unmet needs — route to `/dev-intent`, not memory.** A correction or review finding that reveals
  missing *product* behavior (a capability nobody built) is not a process rule. Propose a
  `dev-intent` draft for it; memory records how work happens, intents record what should happen.

Never record secrets. Rules are process, not credentials.

## When invoked (distill + promote)

1. **Require the review boundary:** run only after the PR review loop has completed and the user has confirmed the review outcome. Before that point, produce no durable memory or config change; keep candidate observations ephemeral.
2. **Read** `.agent/memory.md` → `## Learned conventions`; this is the only long-term memory Scout should load by default. Also read the raw feed `.agent/observations.jsonl` (mechanical captures — branch_kind, commit_convention, changed_dirs, merge counts from `scripts/capture.sh`) and fresh judgment signals (recent `git log`, merged PRs, this session's corrections).
3. **Distill:** merge duplicates, bump `confidence` (times seen) and `last seen`, drop rules contradicted by newer explicit instruction (note the supersession).
4. **Present the distilled candidate memory** with provenance — including `Lands in` — and ask the user to confirm which rows may be written to `.agent/memory.md`. Only confirmed rows become long-term memory. A row that should reshape the next cut and is tagged `worker` is a miss: retag it `splitter` before asking.
5. **Propose promotions** — for any confirmed rule that is stable (confidence ≥ 3, or an explicit user rule) *and* maps to a config key, show a concrete `.agent/config.yml` diff and ask before applying:

   | Learned signal | Promote to (`.agent/config.yml`) |
   |---|---|
   | Repeated test/lint/build/typecheck/dev command for a subproject | `dev-task.subprojects.<name>.{test,lint,build,typecheck,dev}` |
   | Consistent branch naming | `dev-task.branch_pattern` |
   | Commit style (conventional vs plain) | `dev-task.commit_convention` |
   | Squash/merge/ask-before-merge behavior | `dev-task.ask_before_merge` |
   | Which paths map to which tracker project | `dev-plan-sync.routing[]` |

   Before promoting task settings, rename an existing `routine-developer-task:` block to `dev-task:` if the latter is absent, preserving all its settings. When both exist, use `dev-task:` without merging the legacy block.

   Apply confirmed promotions by editing the config or running `bash <dev-init>/scripts/init.sh --env`, then `--validate`.
6. **Write back** only the confirmed compacted table (bumped confidence, superseded rows removed) and report: promoted, kept-soft, superseded. This is the required post-review knowledge-distillation step.

## External memory bridge (opt-in)

The core loop is pure in-repo (git + `.agent/`). If the operator has an external memory layer connected — **mempalace**, **claude-mem**, Claude **native**, **codex** Memories, **supermemory**, or **mem0** — `/dev-learn` can bridge to it. This is **agent-mediated**: you use whatever store is actually present; if none is, **skip silently** (portability — a fresh clone, CI, or another user's setup is unaffected).

Enable per repo via config `dev-learn.memory_sources` (default `[]` = off). Sub-keys: `push` (default true), `pull` (`off` | `guarded`, default `guarded`).

**Push (repo → store) — low risk, do when `push: true` and a source is enabled:**
After distilling, mirror the *confirmed hard rules* + a one-line repo summary up to the store, tagged by repo (e.g. mempalace drawer keyed to the repo; claude-mem observation; native memory entry). This teaches the operator's cross-project memory about *this* repo. Safe: you're only exporting already-committed, secret-free rules.

**HTTP MCPs on Cursor Cloud.** `supermemory` and `mem0` work on Cloud Agents when the server is enabled there. Prefer HTTP transport (Cursor proxies it; credentials never land in the VM). `needsAuth` or a missing namespace → skip silently; do not block Learn on a connect prompt.

**`supermemory`** — HTTP MCP. Detect: a Supermemory tool namespace is present and authenticated. Push: `add_memory` with confirmed rules and the repo id in the content. Resolve a space keyed to this repo via `listSpaces` and pass `containerTag`; if none exists, skip rather than writing into a personal/default space that mixes projects. Pull: `search_memory` / `listMemories` in that same repo space only — never the account-default space. Secret filter, provenance `via supermemory`, confirm.

**`mem0`** — HTTP MCP. Detect: a Mem0 namespace is present and authenticated (`needsAuth` → skip). Tool names vary by server (`add_memory` / `search_memories` on the official connector; `add-memory` / `search-memories` on some forks) — use whatever the connected server exposes. Push: add confirmed rules scoped to this repo (`appId` or metadata, not a bare user-global write). Pull: search with the same repo scope; never a default `userId` that spans every project. Secret filter, provenance `via mem0`, confirm.

**`codex` is pull-friendly and push-passive.** Codex Memories are a local store under `$CODEX_HOME/memories/` (default `~/.codex/memories/`), off until `[features] memories = true`. There is no MCP and no write API; Codex generates files from idle sessions and treats them as generated state — do not hand-edit them as the control surface. Detect: `CODEX_HOME` or `~/.codex` exists and either `config.toml` enables memories or `memories/` is present; else skip silently. Push: leave confirmed rules in `.agent/memory.md` (source of truth). If this session is Codex with `generate_memories`, the session itself is the write — report that extraction is async (idle + rate-limit headroom), not immediate. Pull (guarded): read `memories/` for durable entries that mention this repo (name, path, or remote); same secret filter, provenance `via codex`, confirm before writing `.agent/memory.md`.

**Pull (store → repo) — high risk, only when `pull: guarded`:**
Query the store **scoped to this repo** (by repo name / path) for dev conventions, and treat results as *candidate* `## Learned conventions` rows — run them through the same distill + **confirm before writing** the committed `.agent/memory.md`. Hard filters, non-negotiable:

- **Repo-scope only** — never import another project's or global/personal notes.
- **Secret filter** — drop anything containing credentials, tokens, hosts, `.env` values, access details. Memory stores often hold these; the repo file must not.
- **Provenance** — tag imported rows "via `<source>`" so they're reviewable.
- **Confirm** — the user OKs each imported row before it lands in a committed file.

If `memory_sources` is empty or no matching store is present, do neither — the in-repo loop is complete on its own.

## Guardrails

- **Confirm before config.** Promotion edits `.agent/config.yml` only with the user's OK — no silent drift.
- **Provenance.** Every rule cites the task/commit/PR that taught it; low-confidence stays soft.
- **Newer instruction wins.** An explicit user instruction overrides a learned rule; flag the conflict instead of guessing.
- **In-repo, reviewable.** Memory + config are committed, so learnings show up in PRs — not a black box.
- **No secrets, ever.**

## Mechanical capture — `scripts/capture.sh`

Agent-driven capture (the Learn step) is judgment-rich but skippable. `scripts/capture.sh` is the deterministic backstop: run at session `Stop` (or manually), it appends one raw observation per run to `.agent/observations.jsonl` — branch, `branch_kind`, commit count, `commit_convention` (conventional vs plain), merge count, changed top-level dirs. It stores **only derived signals** (no commit messages/diffs) so no secrets leak, and is idempotent via `.agent/.last-capture`. It is opt-in per repository: without `.agent/config.yml` (in the worktree or the main checkout) it exits without creating anything; pass `--force` for a manual capture in an unconfigured repo.

When you `/dev-learn`, fold `observations.jsonl` into the distill: e.g. many rows with `commit_convention: conventional` → promote `commit_convention`; a dominant `changed_dirs` value with a repeated command → a subproject rule. `observations.jsonl` + `.last-capture` are machine-local scratch — gitignore them; the curated `memory.md` and `config.yml` are what get committed.

Plugin installs include a native `Stop` hook for Claude Code and hook-capable Codex hosts (the same `hooks/hooks.json` that also ships the `dev-task` `UserPromptSubmit` backstop). Skills-only installs need manual wiring: see README "Self-teaching" for Claude Code or "Cross-agent specifics" for the Codex CLI `notify` fallback. Use one capture registration per host, and keep the native hook enabled.
