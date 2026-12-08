# AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208

- **Task / Owner:** `AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208`; Remote owns the Gateway error-boundary correction, focused regression, task/ledger/license records, PR and CI.
- **Base:** `master@c090152db90aadabc20bb6e8011f8b8edb5dbf61`.
- **Observed failure:** owner-triggered Cloud Text E2E failed with `TOKEN_BUDGET_UNKNOWN`; the dispatcher stack exposes only the Gateway's sanitized outer error.
- **Root cause:** Gateway preserved typed `AiModelGatewayException` but normalized the Responses adapter's already-sanitized `AiOpenAiResponsesException` to generic UNKNOWN, hiding stable auth/HTTP/protocol/count errors.
- **Correction:** add `AiTokenBudgetPreflightFailure` exposing only a stable code; implement it on the existing Responses adapter exception; preserve that code at Gateway. Untyped failures remain UNKNOWN and fail closed.
- **Safety:** no retry, fallback, budget relaxation, guessed token estimate, dispatch-before-preflight, or Provider body/credential logging.
- **Acceptance:** all five §15 gates must pass on the exact final PR HEAD. The previous live run remains FAILED; rerun the owner-only Text E2E against the actual merged SHA.
