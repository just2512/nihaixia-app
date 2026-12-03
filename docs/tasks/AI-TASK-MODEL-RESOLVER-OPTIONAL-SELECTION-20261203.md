# AI-TASK-MODEL-RESOLVER-OPTIONAL-SELECTION-20261203 — distinguish absent selection from invalid selection

> Status: IN_PROGRESS / runtime-routing prerequisite
> Owner: Remote
> Base: master \`cdceef4da21f2a81617bba516c66ca64f7757fc9\`
> Branch: \`feat/ai-task-model-resolver-optional-master-cdceef-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§2, 3, 13, 14 Stage 2/3, 14.1, 15

## Goal

Allow the Chat screen to preserve the legacy Native Local route only when the user has not configured a task selection, while detecting explicit Local or Cloud selections. Invalid or unavailable selections must remain errors and must never be converted into a Local fallback.

## Owned paths

- \`lib/services/ai_task_model_resolver.dart\`
- \`test/ai_task_model_resolver_test.dart\`
- \`docs/tasks/AI-TASK-MODEL-RESOLVER-OPTIONAL-SELECTION-20261203.md\`
- Exact task-card registration in \`.reuse/dep5\` and both Fork License inventory reports. Resolver and existing test paths are already registered on master.

## Contract

- Add \`resolveIfConfigured(taskKind)\`.
- Return null only when the corresponding TaskSelection row is absent.
- Return the exact validated model/provider/local asset when an explicit or inheritance selection exists.
- Database read errors, malformed rows, model/provider disablement, missing credentials, missing assets and metadata mismatches preserve the same stable exceptions as \`resolve()\`.
- Keep \`resolve()\` behavior unchanged: generative tasks with no selection still throw \`AI_MODEL_NOT_CONFIGURED\`; Embedding/Reranking may remain deterministic-unconfigured.
- Read the selected row once per call and share the same validation implementation to avoid a routing probe validating a different snapshot than the resolver itself.
- This is a routing probe only. It does not dispatch, infer capability from names, change a selection or fall back between Local and Cloud.

## Tests

- No Text Reasoning TaskSelection returns null from the optional resolver but continues to throw from strict \`resolve()\`.
- An explicit Cloud selection returns the validated Cloud model/provider identity.
- A persisted explicit selection referencing a missing ModelConfig throws \`AI_MODEL_CONFIG_NOT_FOUND\` rather than returning null.

## Acceptance

Keep Draft until Branch validation including the changed test, Flutter regression, Android arm64/JVM, PR required gate and Fork License are SUCCESS on this exact final HEAD. This PR supplies a routing distinction only; it does not claim Cloud Chat-screen wiring, token preflight availability, real Provider E2E or Find N2 acceptance.
