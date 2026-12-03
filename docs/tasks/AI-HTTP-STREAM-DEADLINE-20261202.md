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


## Rebase closeout — 2026-12-02

Rebased to post-#663 master `d4a82f6dbccd43ad195ddceb96117053708f411a`. Only the dedicated streamed-response absolute-deadline regression and its task card are included beyond master; all metadata was refreshed on that same base. Previous SHA CI does not carry forward.


## Rebase after PR #671

- Updated base: `master@5bffdd8f085850eaa63c678250d1cd11755ae476`, including merged Stage 3 request privacy boundary and the already integrated Stage 3 provider/runtime layers.
- This PR still owns only the stream-deadline regression test and this task card; `AiHttpTransport` production code and the existing #664 tests are unchanged.
- Shared DEP5 and inventory reports were refreshed from current master and extended only with these two exact paths.
- All five gates must be re-run on the final rebased HEAD; previous SHA results are historical only.


## Rebase after PR #673

- Updated base: `master@5523d9ae93888f368c6bd17b4a8a20c53cbbde57`, including Provider/Model pin validation and Token budget preflight at the Gateway.
- This PR still owns only the absolute stream-deadline regression test and task card; production transport and other HTTP/SSE tests remain unchanged.
- Shared DEP5 and Fork inventory were rebuilt from current master and extended only with these two exact paths.
- All five gates must be re-run on the final rebased HEAD; previous SHA results are historical only.
