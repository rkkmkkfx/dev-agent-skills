# Refactor Subskill

Use for `[refactor]`.

## Goal

Improve structure without changing behavior.

## Rules

- Behavior must remain equivalent.
- Tests should prove no behavior change.
- Avoid mixing refactor with feature changes.
- Keep diff reviewable.
- Prefer mechanical, incremental changes.

## Plan

```txt
Current structure:
Target structure:
Behavior-preserving checks:
Files to move/change:
Risk:
Rollback plan:
```

## Validation

Run tests that cover touched behavior. If no tests exist, add characterization tests where practical.

## PR Body Focus

```txt
What changed structurally:
What did not change behaviorally:
How equivalence was checked:
```
