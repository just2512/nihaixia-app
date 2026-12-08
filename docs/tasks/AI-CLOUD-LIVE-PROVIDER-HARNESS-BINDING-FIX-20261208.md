# AI-CLOUD-LIVE-PROVIDER-HARNESS-BINDING-FIX-20261208

- **Task ID:** `AI-CLOUD-LIVE-PROVIDER-HARNESS-BINDING-FIX-20261208`
- **Owner:** Remote owns the three opt-in Provider harness corrections, task/ledger/license records, PR and CI. Local owns Find N2 device TRACE only.
- **Base:** `master@7a7b3241fce8a3f0ca60bf0e23c7861785a53390`
- **Branch:** `fix/live-provider-harness-bindings-20261208`
- **Plan:** `docs/ai-local-cloud-model-development-plan.md` §14 Stage 9 and §15; `docs/ai-parallel-execution-protocol.md` §3–5.
- **Production scope:** none. This task changes only the manual live Provider test harnesses.

## Defect

The Cloud Text live E2E failed before issuing a Provider request because its test binding replaced the real `dart:io HttpClient` with a test HTTP override. PR #799 corrected Text by initializing the normal `WidgetsFlutterBinding`, which supplies `WidgetsBindingObserver` support required by `AiRuntimeAccessCoordinator` without installing the fake HTTP override.

The Cloud Reranker, Image and Audio live harnesses still initialized `TestWidgetsFlutterBinding` while sending real HTTPS requests through `http.Client`. They shared the same known test-HTTP interception risk.

## Correction

- Import `package:flutter/widgets.dart` in the Reranker, Image and Audio harnesses.
- Replace `TestWidgetsFlutterBinding.ensureInitialized()` with `WidgetsFlutterBinding.ensureInitialized()`.
- Keep the ordinary Flutter test package, production `AiRuntimeAccessCoordinator`, real HTTP client, HTTPS endpoints, synthetic payloads, exact request-count checks and response assertions.
- Do not change the live workflow, Provider Secrets, production Gateway/Adapter, authorization, consent, token policies, retries, fallback, replay or user-facing behavior.

## Files

- `tool/provider_e2e/cloud_reranker_app_live_provider_e2e_test.dart`
- `tool/provider_e2e/cloud_image_provider_live_e2e_test.dart`
- `tool/provider_e2e/cloud_audio_provider_live_e2e_test.dart`
- This task card, the execution ledger and the three existing Fork license inventories.

## Acceptance

1. The three harnesses use the normal Widgets binding and retain real HTTPS transport.
2. Exact PR HEAD passes all five §15 gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED is not PASS.
3. After merge, verify Push CI on the actual merge SHA.
4. Real Provider E2E remains MISSING until each manual task-specific dispatch succeeds against the exact merged SHA. Mock/ordinary CI does not prove live Provider interoperability.
5. No Find N2 device status is changed or inferred by this task. Release signing and issuer trust prerequisites remain separate.

## Rollback

Revert this isolated harness-only PR. No production data, schema, runtime, installed model, user preference or signing state is touched.
