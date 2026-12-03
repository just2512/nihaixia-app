# AI-CLOUD-TYPED-RESPONSE-RESOLUTION-20261203 — resolve Cloud decoded results through App-owned evidence

> Status: IN_PROGRESS / isolated Stage 3 typed-result bridge
> Owner: Remote
> Base: master \`cdceef4da21f2a81617bba516c66ca64f7757fc9\`
> Branch: \`work/ai-cloud-typed-response-resolution-master-cdceef-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 5, 13, 14 Stage 3, 14.1, 15

## Goal

Allow the Cloud reasoning path to reuse the exact App-owned evidence/source resolution and provenance-leak checks already used by the Native raw-response path. The Cloud response adapter has already validated the untrusted completion text into a \`ReasoningResponseDecodeResult\`; this task adds a second, typed resolution seam without re-parsing or re-trusting raw JSON.

## Owned paths

- \`lib/services/reasoning_knowledge_answer_adapter.dart\`
- \`test/reasoning_knowledge_answer_adapter_test.dart\`
- \`docs/tasks/AI-CLOUD-TYPED-RESPONSE-RESOLUTION-20261203.md\`
- Exact registration of the new task card in \`.reuse/dep5\` and both Fork License reports. The two existing adapter/test paths are already registered on master.

No changes to \`LocalAiInterviewScreen\`, \`LocalAiService\`, Native channels/transaction ledger, Cloud Dispatcher, Cloud Invocation Service, Gateway, Provider adapter, DTOs, consent repository or database schema.

## Contract

- Add \`resolveDecodedConversationAnswer\` accepting the strict decoder result produced by \`AiCloudReasoningResponseAdapter\`.
- Reuse the same request-local evidenceId → App sourceId resolution, evidence-required answer policy, omission binding and internal-provenance/backlink leak rejection as \`decodeAndResolve\`.
- Verify the decoded response remains bound to the exact request ID and decoder status.
- Re-check ranked/known evidence membership and uniqueness before mapping sources.
- Reject tools mode, capability-bearing requests and action proposals. This path remains text-only and grants no execution capability.
- The existing Native raw-response methods retain their behavior and call the same shared resolution implementation after decoding.
- No screen wiring or live Provider call is included. The next dependent slice may call this helper from the Cloud invocation path after the Consent Repository and Invocation Service are merged.

## Tests

- A valid Cloud adapter decode resolves only the exact App-owned source IDs, and never displays source/evidence IDs or local backlinks.
- A typed response cannot survive when the source map no longer resolves the requested source.
- A typed response cannot bypass the tools-mode rejection.
- Existing raw Native decoding, evidence binding and leak-prevention tests remain unchanged.

## Acceptance

Keep Draft until Branch validation including this changed test, Flutter regression, Android arm64/JVM, PR required gate and Fork License are SUCCESS on the exact final HEAD. This PR supplies typed response resolution only; it does not claim Cloud Chat-screen wiring, live Provider E2E or Find N2 device acceptance.
