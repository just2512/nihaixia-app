# AI-HTTP-STREAM-BOUNDARY-20261202 — AiHttpTransport streamed response lifecycle

> Status: IN_PROGRESS / focused transport regression coverage
> Owner: Remote
> Base: master `d4a82f6dbccd43ad195ddceb96117053708f411a`
> Branch: `work/ai-http-stream-boundary-master-8dcd6bb-20261202`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§3.2, 5.1, 14, 14.1, 15

## Goal

Lock down two security and lifecycle guarantees of the existing shared `AiHttpTransport.postStream()` implementation: streamed response bytes remain bounded, and a caller that rejects a response before consuming its body can cancel the upstream response immediately.

## Owned paths

- `test/ai_http_transport_test.dart`
- `docs/tasks/AI-HTTP-STREAM-BOUNDARY-20261202.md`

No production transport implementation, Gateway, Provider Adapter, DTO, schema, Native runtime, architecture document, execution ledger or Remote-owned license inventory/DEP5 metadata is changed.

## Existing implementation reused

`AiHttpTransport.postStream()` already provides HTTPS-only requests, redirect rejection, request/response byte bounds, one bounded request-plus-stream deadline, stable transport errors and no retries. This task adds direct regression coverage for the streamed response cap and cancellation-before-listen path; it does not introduce another HTTP client or alter transport behavior.

## Tests added

1. A streamed response crossing `maxResponseBodyBytes` must fail with `AI_HTTP_RESPONSE_BODY_TOO_LARGE`.
2. Calling `AiHttpStreamingTransportResponse.cancel()` before subscribing to `bodyStream` must cancel the upstream response stream.

## Explicit exclusions

No real provider request, model discovery, retry, fallback, Gateway registration, provider configuration, Find N2 device claim or production behavior change.

## Acceptance

Keep Draft until the exact final HEAD passes Branch validation (including changed tests), Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED/CANCELLED is not PASS. After merge, verify master Push CI separately.


## Rebase closeout — 2026-12-02

Rebased to post-#663 master `d4a82f6dbccd43ad195ddceb96117053708f411a`. The expanded HTTP streaming regression test remains in its already registered license path; this PR adds only its task card and does not modify the production transport implementation. All five gates must pass on the new HEAD.
