# OpenAI Responses exact token preflight

- Base: `master@9cefd965b0e9988cc259c7905427c9dfd0cbf39c` (post-PR #690 squash merge)
- Branch: `feat/ai-openai-responses-token-preflight-20261203`
- Scope: Stage 3 explicit text protocol module; not App chat-screen wiring or live Provider acceptance.

## Contract

1. Only `openai-responses` / `openai-responses-v1` with explicit Cloud `textReasoning` selection and same Provider binding is accepted.
2. Preflight uses `POST /responses/input_tokens`; `input_tokens` is bound to Provider, ModelConfig ID and exact model identifier as `providerPreflight` evidence.
3. Generation uses `POST /responses` with the same `model`, `instructions`, `input`, plus configured `max_output_tokens` and `store=false`.
4. Structured input is counted by the endpoint; overhead is zero, while Gateway continues to reserve output tokens and fail closed on unknown evidence.
5. Tools, function calls, images, files, assistant-history replay and unsupported input forms are rejected. No tool is executed.
6. Chat Completions usage remains post-hoc only; Chat Completions / TokenRouter without an exact counter remain `TOKEN_BUDGET_UNKNOWN`.
7. Register the same Adapter instance in `AiModelTaskAdapterRegistry` and as Gateway `AiTokenBudgetEvidenceProvider`. App DI/screen wiring remains a separate task.

## Security / ownership

HTTPS only; bounded transport rejects redirects, performs no retries. Credentials remain short-lived Gateway/Vault arguments. Errors expose codes only. Four new paths are registered in DEP5 and both license inventories; ownership evidence remains required.

## Protocol references

- https://developers.openai.com/api/reference/resources/responses/subresources/input_tokens/methods/count
- https://developers.openai.com/api/reference/resources/responses/methods/create

Third-party Providers must independently implement these endpoint semantics. No availability or live chat-screen wiring is claimed.

## Rebase and current acceptance — 2026-12-04

- The PR branch was rebased onto the exact current base master@9cefd965b0e9988cc259c7905427c9dfd0cbf39c; no stale #690-base files were carried forward.
- The current license inventory is based on that master and this PR's four new paths: 1,114 changed paths (949 added, 165 modified, 15 deleted); Fork Commercial 591, Apache+Fork 159, knowledge-base excluded 363, third-party excluded 1. DEP5 exact path/expression coverage passes locally.
- CI evidence from the pre-rebase head is historical and does not transfer. Re-run all five required gates on the final PR HEAD before merge.
- App DI / chat-screen wiring, real Provider E2E and Find N2 device behavior remain outside this PR and are not claimed.
