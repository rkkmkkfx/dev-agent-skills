# Test Subskill

Use for `[test]`.

## Goal

Add or improve test coverage for an existing behavior without changing production behavior unless required for testability.

## Flow

1. Identify the behavior to cover.
2. Locate existing test patterns.
3. Add focused tests near related code.
4. Use minimal mocks/fixtures.
5. Run targeted tests.
6. Report coverage gaps.

## Rules

- Prefer behavior-focused tests over implementation details.
- Avoid broad fixture rewrites.
- Keep tests deterministic.
- Add regression tests for known bugs.
- If production code must change for testability, keep it small and explain why.

## Report

```txt
Behavior covered:
Tests added:
Validation:
Remaining gaps:
```
