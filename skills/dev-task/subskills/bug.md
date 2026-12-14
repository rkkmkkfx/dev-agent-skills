# Bug Subskill

Use for `[bug]` and `[hotfix]`.

## Goal

Find the root cause, fix the smallest responsible surface, add regression coverage, and avoid unrelated cleanup.

## Debug Flow

1. Reproduce or identify the failing path.
2. Locate the responsible boundary:
   - UI
   - API route
   - service
   - DB/query
   - auth/session
   - integration
   - config/deployment
3. Compare expected vs actual behavior.
4. Find the smallest durable fix.
5. Add or update a regression test.
6. Validate.

## Evidence to collect

```txt
Observed behavior:
Expected behavior:
Reproduction:
Likely root cause:
Affected files:
Regression test:
```

## Common checks

```sh
git status --short
rg "<error message>"
rg "<endpoint|function|component>"
git log --oneline -- <file>
```

## Fix Rules

- Do not mask errors unless the current behavior intentionally tolerates partial failure.
- Preserve existing public API unless task asks to change it.
- Add guardrails for null/undefined/empty states.
- Consider concurrency, permissions, retries, and stale cache.
- For download/license/auth bugs, check both server and client assumptions.

## Hotfix Mode

For `[hotfix]`:

- prioritize safe minimal patch
- avoid refactors
- add test if fast
- document risk clearly
- ask before production-affecting actions
