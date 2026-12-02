# AI-TASK-RESOLVER-PERSISTED-SELECTION-20261202 — fail-closed persisted selection parsing

> Status: IN_PROGRESS / focused Stage 2 regression
> Owner: Remote
> Base: `master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Branch: `test/ai-task-resolver-persisted-selection-master-8dcd6bb-20261202`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§2, 14, 14.1; Stage 2 task-model resolution boundary

## Goal

Verify that an invalid persisted task-selection combination is rejected at the repository/resolver boundary and cannot be interpreted as an absent Embedding selection or silently fall through to the deterministic retrieval path.

## Owned paths

- `test/ai_task_model_resolver_test.dart`
- `docs/tasks/AI-TASK-RESOLVER-PERSISTED-SELECTION-20261202.md`

No production resolver, DTO, database schema, Gateway, Native code, settings UI, architecture document, execution ledger or Remote-owned license inventory/DEP5 metadata is modified.

## Regression

The v9 table constrains the task key and selection mode independently. It intentionally leaves cross-field validity to `AiTaskModelSelection`. The test persists a syntactically allowed but semantically invalid row: `embedding + inherit_text_reasoning`.

The DTO rejects the combination while the repository materializes it. `AiTaskModelResolver.resolve(embedding)` must normalize that persisted-state failure to `AI_TASK_SELECTION_UNAVAILABLE`; it must not treat it as a missing selection and return `deterministicUnconfigured`.

## Acceptance

Keep Draft until the exact final HEAD passes Branch validation (including the changed resolver test), Flutter regression, Android arm64/JVM, PR required gate and Fork License. Remote registers this new task-card path in DEP5 and the Fork License inventory on this branch before final acceptance. No Find N2, Provider E2E or runtime capability is claimed.


## Rebase closeout — 2026-12-02

Rebased to post-#663 master `d4a82f6dbccd43ad195ddceb96117053708f411a`. The persisted selection regression test already exists in master and is retained with this PR's additional malformed-row and persisted-selection cases; only this PR's task card is newly registered. All five gates must rerun on this exact HEAD.
