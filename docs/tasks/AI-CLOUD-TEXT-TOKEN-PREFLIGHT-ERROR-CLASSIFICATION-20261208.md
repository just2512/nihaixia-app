# AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208

- **Task / Owner:** `AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208`; Remote owns the Gateway error-boundary correction, focused regression, task/ledger/license records, PR and CI.
- **Base:** `master@c090152db90aadabc20bb6e8011f8b8edb5dbf61`.
- **Observed failure:** owner-triggered Cloud Text E2E failed with `TOKEN_BUDGET_UNKNOWN`; the dispatcher stack exposes only the Gateway's sanitized outer error.
- **Root cause:** Gateway preserved typed `AiModelGatewayException` but normalized the Responses adapter's already-sanitized `AiOpenAiResponsesException` to generic UNKNOWN, hiding stable auth/HTTP/protocol/count errors.
- **Correction:** add `AiTokenBudgetPreflightFailure` exposing only a stable code; implement it on the existing Responses adapter exception; preserve that code at Gateway. Untyped failures remain UNKNOWN and fail closed.
- **Safety:** no retry, fallback, budget relaxation, guessed token estimate, dispatch-before-preflight, or Provider body/credential logging.
- **Acceptance:** all five §15 gates must pass on the exact final PR HEAD. The previous live run remains FAILED; rerun the owner-only Text E2E against the actual merged SHA.


## Follow-up correction after full regression

- Full Flutter CI exposed a compatibility regression: a Responses adapter model-contract mismatch was being surfaced as a typed Provider preflight failure when the configured protocol was Chat Completions.
- Narrowed the typed failure contract to the remote token-count exchange only. Adapter/model contract, request, consent and credential failures remain untyped and therefore normalize to `TOKEN_BUDGET_UNKNOWN` at Gateway.
- The existing Chat Completions no-matching-preflight test remains authoritative and must pass unchanged.


## Follow-up: sanitized HTTP rejection diagnostics (2026-12-08)

- **Evidence:** owner-dispatched Cloud Text live Provider run `48074058731`, target SHA `0e100348a3851f80c195fc053592e87f2b47847a`, returned `AI_OPENAI_RESPONSES_HTTP_REJECTED`. The transport received a non-2xx response, but the prior generic code did not identify whether token preflight or generation failed and did not retain the HTTP status.
- **Narrow correction:** the generic non-2xx fallback now reports only the operation phase (`TOKEN_COUNT` or `GENERATION`) and numeric HTTP status. Existing specialized 401/403/429/5xx mappings remain unchanged.
- **Privacy:** response bodies, response headers, request payloads, credentials and Provider error text remain excluded from exception codes/logging.
- **Regression:** adapter tests cover both preflight and generation HTTP 400 paths, assert the distinct phase/status codes and verify that provider response text is not surfaced.
- **Behavior unchanged:** no retry, fallback, replay, provider switch, token-budget relaxation, or extra request is introduced. Re-run the real owner-only workflow only after this correction merges; target the resulting exact merge SHA.
