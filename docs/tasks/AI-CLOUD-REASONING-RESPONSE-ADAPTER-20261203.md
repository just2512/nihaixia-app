# AI-CLOUD-REASONING-RESPONSE-ADAPTER-20261203 — bind cloud completion to request-local evidence

> Status: IN_PROGRESS / isolated Stage 3 response boundary
> Owner: Remote
> Base: master \`e81fdd99527c88f026e0961f870dc4bd479132dd\`
> Branch: \`work/ai-cloud-reasoning-response-adapter-master-e81fdd9-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 13, 14, 14.1, 15

## Goal

Reuse the existing \`ReasoningResponseCodec\` to validate the content returned by a Cloud text completion against the exact original \`ReasoningRequest\`. Bind request ID, ranked evidence IDs and known candidate IDs without duplicating the JSON decoder.

## Owned paths

- \`lib/services/ai_cloud_reasoning_response_adapter.dart\`
- \`test/ai_cloud_reasoning_response_adapter_test.dart\`
- \`docs/tasks/AI-CLOUD-REASONING-RESPONSE-ADAPTER-20261203.md\`
- Exact Fork License registration for these three actual new paths in \`.reuse/dep5\` and both inventory reports.

No changes to \`ReasoningResponseCodec\`, \`ReasoningRequest\`, Provider Adapter, Gateway, Settings UI, database schema, Native runtime, or existing open PR-owned paths.

## Contract

- The adapter accepts provider-neutral completion text and the original immutable \`ReasoningRequest\`.
- It derives ranked evidence IDs and known evidence IDs only from that request; the caller cannot substitute a broader evidence set after inference.
- Request ID mismatch, unknown ranked references, malformed JSON, empty content and unexpected attachment payloads retain the existing Codec's EMPTY / PARSE_FAILED / UNKNOWN distinctions.
- Cloud text requests with tools/capability permissions or image/audio attachments fail closed as UNKNOWN.
- Model-produced action proposals are not authorized on this cloud text path; the adapter passes an empty capability allowlist to the existing Codec.
- It performs no network I/O, source lookup, consent persistence, retry, capability authorization or action execution.

## Tests

Ten focused tests cover exact request/evidence binding, EMPTY, malformed JSON, request mismatch, unranked evidence, unknown omitted IDs, action proposals, tool scope, image/audio scope and unexpected attachment payload.

## Acceptance

Keep Draft until Branch validation including this new test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR establishes a response decoding boundary only; it does not claim a real provider request, Gateway registration or Find N2 acceptance.


## Rebase after PR #671

- Updated base: `master@5bffdd8f085850eaa63c678250d1cd11755ae476`, including the provider-bound request privacy builder from PR #671.
- This response adapter remains an isolated codec boundary; no Gateway, Provider Adapter or Core-2 paths are modified.
- Shared DEP5 and Fork inventory were reconstructed from current master and extended only with this PR's task/source/test paths.
- All five gates must run on the new final HEAD; prior-head results are historical only.


## Rebase after PR #673

- Updated base: `master@5523d9ae93888f368c6bd17b4a8a20c53cbbde57`, including Gateway Provider/Model pinning and Token budget preflight integration.
- This PR remains a standalone response codec boundary; no Gateway request selection or Core-2 retrieval paths are modified.
- Shared license metadata was rebuilt from current master and extended only with the three paths owned by this PR.
- All five gates must be re-run on this exact final HEAD; older results are historical only.
