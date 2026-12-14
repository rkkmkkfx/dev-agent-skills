# Docs Subskill

Use for `[docs]`.

## Goal

Update documentation accurately with minimal unrelated edits.

## Flow

1. Locate the docs source and generated outputs, if any.
2. Identify whether docs are hand-written, CMS-driven, or generated.
3. Update only relevant docs.
4. Check links, examples, commands, images, and version references.
5. Run docs build or lightweight validation when available.

## Rules

- Do not invent behavior.
- Prefer verified commands and real paths.
- Keep examples copy-pasteable.
- Update screenshots/images only when requested or necessary.
- If docs are generated from CMS or source comments, update the source of truth.

## Report

```txt
Docs changed:
Source of truth:
Validation:
Follow-ups:
```
