# CORE3-2-3 — real attachment retention and resend behavior

> Status: IN_PROGRESS / latest-master replacement
> Baseline: master@6b48ec73ca9310c500cc497dcc8d8616fb26f348
> Branch: fix/CORE3-2-3-attachment-behavior-master-6b48-20261129
> Owner: Remote Flutter behavior + widget regression. Integration owns license inventory and ledger single-writer updates.

## 1. User-visible invariant

A structured-response protocol rejection is not a validated success, but it must not consume the user's original input or pending attachment. The user must be able to correct/retry the same turn without reselecting or rerecording the attachment.

For one turn with text plus photo/audio:
- protocol rejection keeps the original composer text;
- the attachment chip remains visible;
- the app-private attachment file remains present;
- the rejected Native request is explicitly rejected / terminalized, and must not be replayed as the same request;
- the next user-initiated send creates a new request but carries the same attachment file path again;
- only a subsequently protocol-validated answer consumes the attachment and removes the cached file/chip.

A protocol rejection must not be persisted as an assistant success answer.

## 2. Native finalize / SQLite acknowledgement invariant

If Native finalize has already confirmed a validated answer but the first SQLite terminal write fails, retry only the idempotent terminal persistence. When the retry returns recorded/alreadyRecorded, return the original validated answer to the UI. Never rerun inference or Native finalize. If terminal persistence remains unknown, preserve UNKNOWN and do not deliver the answer as durable success.

## 3. Implementation in this slice

- In sendStructuredAnswer, after Native finalize confirmation, capture the terminal retry result. If it is recorded/alreadyRecorded, return the original validated answer just as sendStructuredTools does.
- In the attachment send path, delete cached files and clear composer attachment state only when protocolValidated is true.
- Keep all rejection/error/UNKNOWN handling fail-closed; this change is not permission to mark a rejected response as successful or to replay the same Native request.

## 4. Real Widget regression

The new behavior test uses:
- a real temporary directory and an actual attachment file;
- the injected recording path/store, recorder and recording file inspector;
- the production LocalAiInterviewScreen composer/send actions;
- a fake Native service that sends a first structured reply with a deliberately mismatched requestId, then sends a valid response on the next user tap.

Assertions:
1. First send captured the real attachment path and was rejected; no finalized answer was recorded.
2. Original user text remains in the TextField.
3. Attachment chip remains visible and the exact file still exists.
4. Second user tap sends the same exact file path again with the same composer text.
5. The second response finalizes successfully; only then does the app remove the chip and delete the file.
6. No Flutter exception occurs.

A separate real Widget regression must also inject the first `REASONING_TURN_FINALIZED` SQLite write failure after Native finalize has confirmed. The idempotent terminal persistence retry must succeed, the original validated answer must be returned and persisted, and inference plus Native finalize counts must each remain exactly one. If retry remains unconfirmed, keep UNKNOWN and do not display it as a durable success.

The tests are Widget/service behavior tests. Do not replace them with source-string scans, comments inspection, or brittle file-content assertions.

## 5. Allowed paths

- lib/screens/local_ai_interview_screen.dart
- test/local_ai_interview_screen_test.dart
- this task card
- Integration-only Fork License inventory and execution ledger files

Do not change Native MethodChannel protocol, response schema, database schema, Credential Vault, unrelated assistant modes or attachment file ownership rules. Keep changes limited to the two verified behavior seams and tests.

## 6. Acceptance

Create the replacement PR from the latest master with Integration-owned license metadata. For the final exact PR HEAD, Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all be SUCCESS. SKIPPED is not PASS. After merge, recheck master Push CI.

This task has no Find N2/device evidence. Device acceptance remains in the unique Local handoff and must remain UNKNOWN until real device TRACE exists.
