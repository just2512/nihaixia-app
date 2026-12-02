# AI-HTTP-STREAM-DEADLINE-20261202 — absolute deadline and upstream cancellation

> Status: IN_PROGRESS / focused regression coverage
> Owner: Remote
> Base: master \`9cc193775685a73ef20f8d8e90738bc585628a38\`
> Branch: \`test/ai-http-stream-deadline-master-9cc1937-20261202\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§13, 14, 14.1, 15

## Goal

Add an independent regression test for the existing \`AiHttpTransport.postStream()\` absolute response deadline. The upstream emits periodic chunks, but progress must not extend the one request-plus-response deadline; when the deadline expires, the transport must surface \`AI_HTTP_TIMEOUT\` and cancel the upstream subscription.

## Owned paths

- \`test/ai_http_transport_stream_deadline_test.dart\`
- \`docs/tasks/AI-HTTP-STREAM-DEADLINE-20261202.md\`
- Exact Fork License registration for these two paths in \`.reuse/dep5\` and both inventory reports.

This task does not modify \`lib/services/ai_http_transport.dart\`, \`test/ai_http_transport_test.dart\` (owned by #664), any Provider Adapter, Gateway, DTO, database schema, Native runtime or Find N2 device handoff.

## Existing implementation reused

The current transport starts one stopwatch before request send, computes the remaining total deadline after headers arrive, and installs one timer for the streamed response. The test exercises that existing contract with a progress-producing upstream stream; it does not add a second timer, retry, or transport implementation.

## Test

- Emit response chunks every 10 ms.
- Configure an 80 ms total request timeout.
- Assert the consumer receives the stable \`AI_HTTP_TIMEOUT\` error even though chunks continue to arrive.
- Assert the underlying stream's cancellation callback completes within one second.
- Assert at least one progress chunk was emitted, so the test does not pass by timing out before the response stream starts.

## Acceptance

Keep Draft until Branch validation (including this new test), Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. SKIPPED/CANCELLED is not PASS. This is transport-contract test evidence only; it does not establish a real Provider call or Find N2 device acceptance.
