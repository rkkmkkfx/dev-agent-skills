---
name: dev-spine
description: Optional Spine-inspired nested task scopes and compact context handoffs for long-running development work.
---

# dev-spine

A portable, deterministic, file-backed context projection. This does NOT intercept model calls, erase host history, or implement native context replacement.

## CLI

Requires Node.js 18+. Invoke the script relative to the installed skill directory:

- init: node <skill-dir>/scripts/spine.mjs init --task TASK --title "Goal" --root WORKTREE
- open: node <skill-dir>/scripts/spine.mjs open --task TASK --id SCOPE --title "Work unit" --root WORKTREE
- close: node <skill-dir>/scripts/spine.mjs close --task TASK --id SCOPE --summary "Results and evidence" --root WORKTREE
- block: node <skill-dir>/scripts/spine.mjs block --task TASK --id SCOPE --reason "Blocker" --root WORKTREE
- resume: node <skill-dir>/scripts/spine.mjs resume --task TASK --id SCOPE --root WORKTREE
- context: node <skill-dir>/scripts/spine.mjs context --task TASK --root WORKTREE
- status: node <skill-dir>/scripts/spine.mjs status --task TASK --root WORKTREE

State is stored in .agent/spine/TASK.json under the worktree. Only one writer per task; simultaneous writes are unsupported.

## Usage in dev-task

Use optional nested scopes inside long phases, particularly Build, without changing the Scout → Roast → Spec → Plan → Build → Verify/UAT → Review/Learn → Teardown pipeline. Before context reset, close completed scopes with concise evidence (paths, command exit codes, decisions, remaining risks); use the context output plus targeted repository reads to restart. Keep canonical phase handoffs in .agent/handoffs/TASK/. Do not treat an agent summary as proof of passing tests.

Never store tokens, secrets, private keys, sensitive logs, or credentials in scope summaries. Preserve isolated worktrees, protected branches, explicit merge approval, and mandatory Teardown. If no Node runtime is available, use the existing handoff workflow unchanged.

## Limits

This is a portable Spine-like MVP, not the paper's full pre-inference context compiler. Full history replacement requires deeper harness APIs. The current runtime tracks scope status and results, not token costs or raw conversations.

## Native lifecycle hooks

Plugin installations register SessionStart, UserPromptSubmit, PreCompact and PostCompact through hooks/hooks.json for Claude Code and hook-capable Codex. The shared Node dispatcher reads only an enabled dev-spine block and a single unambiguous persisted task in the current worktree. SessionStart and prompt submission inject a bounded projection. PreCompact needs no extra disk write because every scope mutation is persisted. Codex also delivers SessionStart with source=compact after compaction; that is the reliable context rehydration point. There is no transcript scraping.

The hook deliberately does not invent task IDs, auto-close semantic scopes, or initialize state in the main checkout. Task startup uses the existing dev-task worktree boundary and its explicit ensure command. Skills-only installs do not register plugin hooks automatically. This is not full LLM message-history replacement.
