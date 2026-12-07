# AI-HTTP-STREAM-IDLE-TIMEOUT-20261207 — Stage 3 Streaming Transport

> Status: IN_PROGRESS / implementation and regression added; exact-HEAD CI pending
> Owner: Remote (HTTP transport, focused test, task card, license metadata, PR and CI)
> Stacked base: PR #754 `fix/ai-chat-adapter-provider-binding-20261207` @ `6ff25b54b323e10680eaaba6077fe936781e0f60`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §5.3 and §15

## Gap

The streaming HTTP transport enforced a total request deadline and a response byte ceiling, but a response could remain silent until the entire total deadline expired. Stage 3 requires bounded waiting for the first token and for gaps between subsequent stream chunks.

## Change

- Adds a separately configurable `streamIdleTimeout` with a conservative 15-second default.
- Starts the idle deadline when the streaming response becomes available, so a stalled first token is bounded.
- Resets the idle deadline only when a response chunk arrives.
- Preserves the independent total request deadline; chunk progress never extends that total deadline.
- Idle timeout uses stable error `AI_HTTP_STREAM_IDLE_TIMEOUT`, cancels the upstream response subscription, and does not retry or replay the POST.
- Buffered POST behavior is unchanged.

## Tests

A focused streaming transport regression holds the response open without yielding its first chunk, expects the stable idle-timeout error, and verifies the underlying response subscription is cancelled. Existing total-deadline, byte-cap, redirect, cancellation, TLS and network error tests remain unchanged.

## Non-goals

- No Provider-specific SSE parsing or protocol changes.
- No change to request/response byte ceilings, credentials, retry policy or redirect policy.
- No claim of real Provider E2E or Find N2 device validation.

## Acceptance

The final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. No skipped or missing result counts as PASS. Retarget to master and rerun all gates after the stacked parent PR is integrated.
