# Feature Subskill

Use for `[feature]`.

## Goal

Implement a requested capability with minimal architecture disruption, clear acceptance criteria, and useful validation.

## Discovery

Identify:

```txt
User-facing behavior:
API/data changes:
UI changes:
Permissions/auth:
Config/env:
Tests:
Docs:
```

## Planning

Plan in slices:

1. data/model/config
2. backend/service
3. frontend/UI/API client
4. tests
5. docs/release notes

## Implementation Rules

- Prefer existing patterns.
- Keep feature flags/config if rollout risk exists.
- Avoid introducing dependencies unless justified.
- Add validation and error handling at boundaries.
- Update types/schemas.
- Add tests for happy path and at least one failure/edge path.

## Acceptance Criteria Template

```txt
- User can ...
- System handles ...
- Existing behavior remains ...
- Tests cover ...
```

## PR Notes

Include:

```txt
Feature summary:
Behavior changes:
Testing:
Rollout risk:
Follow-ups:
```
