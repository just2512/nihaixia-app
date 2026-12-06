# AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205 — Stage 3 production Assistant wiring

> Status: production callsite and regressions submitted; synchronized with post-#728 master; exact-HEAD five-gate rerun required after this task-card-only update. Stage 3 live Provider E2E remains MISSING, so PR stays Draft
> Base: master@22068975d3ca6302a2096644d670229d0e794108 (post-#728 merge)
> Branch: `feat/ai-cloud-text-assistant-callsite-post719-20261205`
> Owner: Remote owns code, tests, task card, shared ledger, DEP5/inventory, PR and CI. Local owns Find N2 device TRACE only. One active modifier per file; no third role.
> Plan: `docs/ai-local-cloud-model-development-plan.md` §3, §9, §10.2, §13.2–13.3 and §14 Stage 3

## Production path

- Read only the persisted `textReasoning` TaskModelSelection and its ModelConfig to determine whether the user explicitly selected Cloud. Absent selection or explicit Local remains on the existing Local path.
- Cloud screen initialization and send readiness do not query Native E4B model status. Cloud readiness uses the existing `AiRuntimeAccessCoordinator`; its `ai_access` entitlement and AI master switch remain the only access gate.
- Reuse `AiCloudReasoningAppRuntime`, Provider-bound consent, Credential Vault, Gateway, token-budget preflight and strict response decoder. No second authorization, credential store, Provider router, retry loop or fallback path is added.
- Cloud is a text-only task route. Attachments are blocked from dispatch; tool/action proposals are not submitted to the Cloud text model. Existing deterministic App tool entrypoints remain separate.
- A Cloud answer does not call Native pending/finalize/reject methods and does not claim Native inference success. The existing AssistantReasoningTurnLedger records FINALIZED or REJECTED; ambiguous transport outcomes record UNKNOWN and are never replayed.
- Cloud turn completion does not read or depend on Native model readiness. Native E4B may remain absent or unloaded while the explicitly selected Cloud text route remains available, subject to the shared access gate.

## Regression

- Adds a test-only Cloud dispatcher seam to the Assistant screen widget.
- The widget regression asserts Cloud dispatch occurs with zero Native status calls and zero Local inference calls, and that a validated Cloud answer is rendered.
- The decoded-answer resolver accepts an explicit evidence requirement so the Cloud response follows the same mode-specific evidence policy as the existing Local response path.

## Acceptance and failure history

- The first callsite CI attempt exposed one Dart type-promotion error: reading `error.code` from a union of unrelated exception types. The helper now narrows each exception type independently; no analyzer rule is relaxed.
- Follow-up commit `8c0a0fc33f986be0331c839145c0ace52b6d2455` fixes the Assistant startup state while persisted task selection resolves. The page uses a static status prompt during resolution; Native status is queried only after Local is explicitly selected. A controlled delayed-selection widget test proves the screen settles without an early Native query.
- The next exact-HEAD run confirmed the delayed-selection test passed but showed that the Local-only widget suite had not pinned its intended runtime. Commit `08f0f250d13e9099fbab14d229661e15b14123f5` sets the test-only default to Local in that suite's setUp and resets it in tearDown. Per-widget Cloud override and delayed resolver retain precedence; production routing is unchanged.
- The following exact-HEAD run exposed the same missing test precondition in `assistant_history_resume_test.dart`: its Local history fixtures had no TaskModelSelection database, so asynchronous selection lookup prevented restoreConversation from running. Commit `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca` explicitly pins Local for that suite and resets the test-only override after each test. No history tests were removed, skipped, renamed or weakened.
- The subsequent full repository regression on `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca` found another family of tests that relied on the old implicit Local startup: `assistant_tool_result_handoff_test.dart` failed 11+ deterministic App tool handoffs because the fixtures did not resolve to Native Local; `herb_contextual_entry_test.dart` and `medical_case_contextual_entry_test.dart` left a 10-second sqflite `getTaskSelection()` transaction timer pending after opening the contextual Assistant route. The pending timer stack points to `AiModelConfigRepository.getTaskSelection` -> `_hasExplicitCloudTextSelection` -> `_refreshStatus`, not an App business timer.
- Commit `9844121b8d354f1e860920c06f3d214a042853aa` fixes only test setup: it pins Local in `assistant_tool_result_handoff_test.dart`, `home_screen_entry_test.dart`, and `local_ai_adaptive_content_test.dart`; it also pins and resets Local in the herb and medical-case contextual entry suites. Together with the preceding screen/history suites, all five direct LocalAiInterviewScreen test suites and both contextual-route suites now state their intended Local runtime. Each override is reset in `tearDown`; no assertion, timer threshold, production default, authorization path, or Cloud behavior is weakened or changed.
- Commit chain for the callsite follow-ups: `8c0a0fc33f986be0331c839145c0ace52b6d2455`, `08f0f250d13e9099fbab14d229661e15b14123f5`, `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca`, `9844121b8d354f1e860920c06f3d214a042853aa`.
- Exact-HEAD CI for `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca`: Branch validation SUCCESS; Fork License SUCCESS; focused Flutter contracts/history/TCM regressions SUCCESS; full Flutter regression FAILURE on the Local tool/contextual test setup described above. Android arm64/JVM was still running its Native local unit tests at the last poll; PR required gate had not yet been confirmed. These results do not apply to the subsequent `9844121b...` test correction, which requires a new exact-HEAD run.
- The connected Windows work session has no Flutter/Dart CLI, so no local Flutter/Dart test execution is claimed. Find N2 acceptance remains a separate later step.
- Stage 3 still requires one real configured Provider end-to-end call under the §14 exit condition. No live Provider call has been executed in this round; Stage 3 must not be marked complete and PR #720 remains Draft until that evidence and all five final-HEAD gates exist.
- New branch HEAD after these test-fixture corrections: `9844121b8d354f1e860920c06f3d214a042853aa`. Its own Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License run have not yet been observed; no prior SHA result carries forward.

## Integration order

PR #719 was merged at 3e2f860514030940a75509f305d54d3cab20475d. PR #726 was merged at 48a9980f48b30bb14d67260cf0a49d5888d88b00; PR #727's independent Reranker drift regression then merged at d06f51145733b1e2e2954ba9dae5d125c6723085. This branch is synchronized with that latest master in merge commit 6eb25de2baee6114bf4c808d5adecf0bd351c009 before any image-attachment callsite work. The existing interview screen and its tests remain owned by PR #720 until it is integrated. Merge only after a configured Provider E2E is recorded and all five gates pass on the final PR HEAD.


## 2026-12-06 post-#728 baseline synchronization

- Latest base: `master@22068975d3ca6302a2096644d670229d0e794108`.
- Parent implementation/restack SHA before this task-card-only update: `9664e2e2d6da1cf1cefe8149a4199ed7d186a746`; branch `feat/ai-cloud-text-assistant-callsite-post719-20261205`.
- Regular merge commit `9664e2e2d6da1cf1cefe8149a4199ed7d186a746` brings the Stage 8 scoped model-editor regression merge into this branch; the Stage 3 code paths and single-owner boundaries are unchanged.
- Previous-parent-SHA CI (not transferable to this task-card update): Fork License SUCCESS (`47611047194`); Branch validation and Flutter full regression are IN_PROGRESS (`47611047127`); Android arm64/JVM and PR required gate have not yet reported.
- Live Provider E2E remains MISSING. This synchronization does not satisfy Stage 3 exit criteria and does not make the PR mergeable for release; keep Draft.


## 2026-12-06 image-attachment boundary regression

- Adds a widget regression to test/local_ai_interview_screen_test.dart for a recovered, valid image while the persisted text task is explicitly Cloud-selected.
- The test verifies the image remains in the App-owned attachment store, the text input and Send action remain disabled, the Cloud text dispatcher is never called, and no Native status/inference path is invoked.
- This protects the current Stage 3 text-only boundary while #723 owns the separate Stage 4 image adapter/runtime. It does not add image Assistant callsite wiring or claim Stage 4 completion.
- The test creates a temporary 480 by 480 PNG in memory; no user photo, external fixture, network call, or API credential is used.
- Live Provider E2E remains MISSING. Provider configuration is supplied through repository GitHub Actions Secrets; desktop environment variables are not evidence of Actions Secret availability. No live request is claimed until the secret-backed GitHub Actions Runner executes the test. Keep Draft until a real configured Provider call is recorded.

## 2026-12-06 recovered-image Widget regression timeout correction

- Exact parent HEAD fbcdef40007d46ba1436a2061573cf21a703fe84 passed static analysis but both changed-test validation and full Flutter regression timed out on the new explicit Cloud text selection recovered-image boundary test after 10 minutes.
- The test exercises real image encoding, image decoding/validation and file ownership operations from a Widget test. The correction moves fixture codec work and filesystem setup/cleanup into tester.runAsync, then uses a bounded real-async wait interleaved with Widget-test pumps so asynchronous recovery continuations can run.
- The semantic assertions remain intact: one App-owned recovered image is retained; text entry and Send stay disabled; Cloud dispatch, Native status and Local inference remain at zero. No timeout threshold was increased, no test was removed or skipped, and no production code or Stage 4 callsite was changed.
- This test-only remediation is awaiting exact-new-HEAD CI. It is not considered fixed until changed-test validation and full Flutter regression both report SUCCESS.

- Follow-up exact-HEAD CI on `c239ed666b07abbd11ab06b1cbf86d7db91f5921` confirms the fake-async hang is gone: the changed-test job reaches and completes the new case in about 36 seconds. It then exposed two fixture-only errors: the test constructed the default record plugin and received `MissingPluginException(create)`, and its Send assertion cast the `RawTooltip` wrapper to `IconButton`. The test now injects the existing no-op recorder and resolves the Send IconButton from the IconButton list by its tooltip. These assertions remain semantic; no production screen or timeout configuration changes. The correction requires another exact-HEAD CI run.

## 2026-12-06 explicit real Provider E2E runner

- Added tool/provider_e2e/cloud_text_provider_live_e2e_test.dart and tool/run_cloud_text_provider_live_e2e.ps1 as a separately invoked, opt-in Stage 3 live-provider test. It is outside the default test/ suite so ordinary CI never sends a provider request or incurs provider cost.
- The runner requires explicit HTTPS base URL, API key, model ID and configured context-window length through YANJI_CLOUD_TEXT_E2E_BASE_URL, YANJI_CLOUD_TEXT_E2E_API_KEY, YANJI_CLOUD_TEXT_E2E_MODEL_ID and YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS; it sets YANJI_CLOUD_TEXT_E2E=1 only after checking these inputs. Missing/invalid config fails closed and never silently skips the test.
- The test stores the key only in an in-memory test Vault, persists an explicit Responses text task selection and Provider-bound user-text consent in an isolated SQLite FFI database, creates the production AiCloudReasoningAppRuntime, then uses a real http.Client through the production HTTPS transport/Responses Adapter/Gateway. It requires the exact Provider preflight endpoint followed by one generation request, and requires the strict ReasoningResponse decoder to return a usable response with the same request ID.
- The recording HTTP wrapper records endpoint URIs only; request headers, bodies, prompt/response text and credential values are never logged. The prompt is synthetic and contains no personal or health information. Max output is bounded to 256 tokens.
- This is a real HTTP Provider E2E execution entrypoint, not a MockClient contract test. It uses an isolated in-memory credential store and an active test entitlement fixture to exercise the production Cloud runtime composition; it does not claim real device entitlement, production UI gesture, or Find N2 behavior.
- The live Provider configuration is supplied through repository GitHub Actions Secrets; the connected desktop environment is not the execution or credential source for this test. The live test has NOT yet been executed by GitHub Actions, so no live Provider result is claimed. Stage 3 remains PARTIAL and PR #720 remains Draft until the secret-backed Runner executes this script against a compatible Provider and all five gates pass on the resulting exact HEAD.

- Analyzer follow-up on exact HEAD abd023a82a780cad4a3d3a09f2e645ab355b124f: the separately invoked file under tool/ correctly stayed outside default widget tests, but the Analyzer reported four invalid_use_of_visible_for_testing_member warnings for its existing test-only SQLite/Vault seams. The harness now documents why it lives outside test/ and suppresses only those four call sites, not the whole file; two string-concatenation infos were converted to interpolation. No production API annotation or analyzer rule was changed. This exact-HEAD correction requires a fresh full CI run.

- Analyzer correction on exact HEAD c7d798e2ead8f81d7627a03a641ffcc5a572295c: both the full Flutter analysis and changed-source validation reported one compile error at the live E2E diagnostic string. The Dart interpolation had retained a literal backslash before the dollar sign, causing the nested join expression to be tokenized as extra positional arguments. Removed the unintended escape so request ID and diagnostic details interpolate at runtime. The initial PowerShell here-string also replaced the non-ASCII synthetic prompt/role text with question marks; these were replaced with explicit ASCII-only, non-sensitive prompt text. This fixes only the E2E test fixture; no production path or lint policy changes.


## 2026-12-06 Provider E2E HTTP method contract

- The opt-in live HTTP recorder now captures request methods alongside endpoint URIs only; it still never records headers, request/response bodies, prompts, or credentials.
- The real Provider E2E asserts that both the matching `/responses/input_tokens` preflight and the single `/responses` generation request use HTTP POST. This makes the preflight/generation transport contract explicit without introducing a MockClient or running a real request in default CI.
- The assertion is part of the opt-in harness and requires a fresh exact-HEAD CI run; live Provider execution remains MISSING until controlled credentials and model configuration are available.

## 2026-12-06 GitHub Actions Secrets-backed live Provider E2E

- Corrected the execution path: the live Provider test is now a dedicated `live-provider-e2e` job in the existing `.github/workflows/flutter-tests.yml`, which is already present on the base branch. This avoids relying on a brand-new workflow file that GitHub would not load from the PR branch before merge.
- The job runs only for same-repository PR #720. It injects `YANJI_CLOUD_TEXT_E2E_BASE_URL`, `YANJI_CLOUD_TEXT_E2E_API_KEY`, `YANJI_CLOUD_TEXT_E2E_MODEL_ID` and `YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS` from GitHub Actions Secrets, and sets `YANJI_CLOUD_TEXT_E2E=1` explicitly.
- GitHub-hosted Ubuntu Runner installs the locked Flutter dependencies and executes `flutter test tool/provider_e2e/cloud_text_provider_live_e2e_test.dart --reporter expanded`. The test uses the real HTTP client and production runtime/Gateway/Responses adapter; it checks the matching POST token preflight, one POST generation request and strict decoded response bound to the request ID.
- `PR required gate` now includes this job and requires `live-provider-e2e=success` specifically for PR #720. Missing Secrets, preflight failure, generation failure or response validation failure therefore cannot silently pass. Other PRs retain their existing required checks and skip this PR-specific live call.
- The temporary new workflow file was removed; no extra workflow or duplicate E2E path remains.
- No desktop environment variable is used or checked. No secret value is printed or written to logs.
- Live Provider acceptance remains `MISSING` until the new job completes successfully on this exact PR HEAD. No real Provider result is inferred from MockClient tests or the ordinary Flutter suite.
