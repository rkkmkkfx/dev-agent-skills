# Agent Project Memory

> Startup continuity also lives in `.agent/state.md`. This file is for
> distilled, durable rules; raw corrections belong in `.agent/corrections.jsonl`.

Use this file for durable, secret-free operational details that future agent sessions should not rediscover.

## Access

- SSH: `<user>@<host>` via existing local key. Do not store private keys here.
- SSH port:
- Jump host / alias:

## Repositories

- Main repo:
- Default base branch:
- Protected branches: `main`, `master`, `staging`, `production`, `prod`, `release`

## Services

- App path:
- Logs:
- Restart command:
- Health check:

## Deploy

- Staging deploy:
  ```bash
  # command here
  ```

- Production deploy:
  ```bash
  # command here, confirmation required
  ```

## Tracker

- Kind: jira | github | linear
- Project / team / repo:
- Issue format:
- Workflow notes:

## Testing

- Targeted test command:
- Typecheck command:
- Lint command:

## Safety

- Never commit or push directly to `main`, `master`, or `staging`.
- Always use a task branch and PR.
- Never merge without explicit confirmation.
- Never store passwords, tokens, private keys, cookies, or `.env` values here.

## Learned conventions

> Auto-maintained by the **Learn** step (end of each task) and distilled by **`/dev-learn`**.
> These are *soft* rules — advisory, read at task start. A stable, high-confidence rule
> can be **promoted** into `.agent/config.yml` via `/dev-learn` (you confirm first).
> A newer explicit user instruction always overrides a learned rule — flag the conflict,
> don't silently follow the stale one. Never record secrets here.
>
> Row format: **rule** · evidence (task date / commit / PR) · confidence (times seen) · last seen · lands in (`splitter` reshapes the next cut; `worker` is the default).

| Rule | Evidence | Confidence | Last seen | Lands in |
|---|---|---|---|---|
| _e.g._ `web` tests run with `pnpm test -w web` | 2026-01-02 · `abc1234` | 3× | 2026-01-02 | worker |
| _e.g._ Squash-merge only; never merge commits | 2026-01-02 · PR #12 | 2× | 2026-01-02 | worker |
| _e.g._ Adapters preserve keyword args exactly | 2026-01-02 · PR #18 | 1× | 2026-01-02 | splitter |
