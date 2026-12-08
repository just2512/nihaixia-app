# AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208

- **Task / Owner:** `AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208`; Remote owns the Gateway error-boundary correction, focused regression, task/ledger/license records, PR and CI.
- **Base:** `master@253582ccdb6a4a6828eb49966c50ee2ba7943820`.
- **Observed failure:** the owner-triggered real Cloud Text E2E failed with `TOKEN_BUDGET_UNKNOWN` from `AiCloudReasoningDispatcher.dispatch`. The stack identifies the Gateway's sanitized outer error, not the underlying Provider/preflight cause.
- **Root cause in error handling:** `AiModelGateway` preserves typed `AiModelGatewayException` from token preflight but converts every other thrown object to `TOKEN_BUDGET_UNKNOWN`. `AiOpenAiResponsesAdapter` emits its own typed, sanitized `AiOpenAiResponsesException`; its stable code was therefore discarded. This can hide auth, HTTP, protocol and malformed-count failures behind the generic budget error.
- **Correction:** introduce the narrow `AiTokenBudgetPreflightFailure` contract exposing only a stable machine-readable code. The Responses adapter's existing sanitized exception implements it; Gateway maps it to `AiModelGatewayException(error.code)`. Untyped exceptions remain `TOKEN_BUDGET_UNKNOWN` and fail closed.
- **Security / behavior:** no provider response body, headers, credential or raw exception text crosses the Gateway boundary. No retry, fallback, budget relaxation, dispatch-before-preflight or token policy change.
- **Regression:** verify a typed sanitized preflight failure retains its stable code, the provider adapter is not invoked, and untyped errors remain UNKNOWN.
- **Acceptance:** all five §15 gates must pass on the exact final PR HEAD; after merge, inspect Push CI at the actual merge SHA. Re-run the owner-only live Text E2E against that merged SHA. The original run remains FAILED; this correction does not convert it to PASS.
