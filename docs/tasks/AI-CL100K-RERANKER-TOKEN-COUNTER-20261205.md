# AI-CL100K-RERANKER-TOKEN-COUNTER-20261205 — Stage 6 production counter binding

> Status: IMPLEMENTED AND INTEGRATED INTO THE COMBINED PR #709; exact-head five-gate CI pending
> Base branch: feat/ai-cloud-reranker-pipeline-post-708-20261205 (master-based PR #709)
> Base SHA: ed9d6b64f059c4bfd024b8938693267529d4de68 (latest master after Stage 7 PR #715 merged); PR #709 retains the merged exact tokenizer prerequisite
> Owner: Remote / Stage 6 Cloud Reranker adapter, request builder, production token counter, tests, task cards, Fork inventory, PR and CI
> Plan: `docs/ai-local-cloud-model-development-plan.md` §14 Stage 6 and §15
> Dependencies: PR #713 exact AiCl100kBaseTokenizer is merged to master; PR #709 request builder and AiTokenizerModelBinding are in the same combined branch

## Scope

Provide the production implementation of the existing request-builder token-counter interface. This PR does not change the request builder, Reranker adapter, Gateway, model configuration schema, task selection or the Stage 7 retrieval path.

## Contract

- Implements `AiRerankerTokenCounter` through the exact `AiCl100kBaseTokenizer`.
- Requires a resolved, explicit, enabled Cloud Reranker selection.
- Builds and retains the existing full `AiTokenizerModelBinding`, including task/runtime/Provider/base URL/protocol/model-config/model identifier/fingerprint/tokenizer identity.
- Refuses missing, UNKNOWN or mismatched tokenizer ID/revision and any other tokenizer family. No model-name guessing, Provider auto-mapping or fallback.
- Counting delegates to the pinned exact BPE service. Exact counter errors propagate to the existing request builder, which fails closed before dispatch.
- The existing Builder continues to compare the full Provider/Model/tokenizer tuple for every request.

## Acceptance

1. Matching model binding is accepted and exact cl100k counts are passed through.
2. Missing, UNKNOWN, wrong tokenizer ID or wrong revision is rejected.
3. Disabled, non-Reranker or non-explicit task selection is rejected.
4. Provider ID and model fingerprint remain part of the immutable binding.
5. All five required repository CI gates are SUCCESS on the exact final PR HEAD.
6. Post-merge master Push CI passes before declaring this slice closed.

## Combined PR #709 integration

- Implementation commit: 656d04cc (feat(ai): bind exact cl100k counter to cloud reranker).
- Reserved-token refusal coverage: 2ba9a321 (test(ai): verify reranker counter propagates tokenizer refusal).
- A builder-level regression additionally verifies that the production counter counts the query and exact title + newline + excerpt projection through AiCloudRerankerRequestBuilder and preserves the original CandidateEvidence mapping.
- The combined PR #709 Fork inventory now contains 1,152 paths and passes the repository's exact DEP5/license checker. PR #714 is no longer a separate code delivery; its counter files are included in #709.
- The combined PR remains Draft while production App Gateway registration and the assistant retrieval callsite remain MISSING.

## Exact-HEAD execution history

- Combined PR #709 HEAD `9d65b836638acde9e96098cbff1aeaeca2a439e8` initially failed Branch validation and Flutter static analysis because four references used the tokenizer instance for the static `tokenizerId` / `tokenizerRevision` getters. The same analyzer diagnostics appeared in both jobs; the remaining 475 analyzer INFO notices were not the failure cause.
- Remote fix commit `fa88285c6384d74d02299a329624850696133e80` corrected the four static identity getter accesses through `AiCl100kBaseTokenizer`; token counting remains delegated to the loaded tokenizer instance.
- The next exact HEAD `ea1014ef...` then exposed two constructor diagnostics: the private named parameter `_tokenizer` could not be passed from the factory and the public `tokenizer` parameter was still required. Fix commit `b8b05c3dee67230301eea6d3615343f190d638f7` restores the public typed parameter `tokenizer`, assigns it to `_tokenizer` in the initializer, and calls the private constructor with `tokenizer:`. No counting, model-binding or fallback semantics changed.
- All five required gates must rerun against the exact HEAD containing this constructor correction. Results on `9d65b836...` and `ea1014ef...` are historical and do not carry forward.

## Non-goals

- Does not infer that arbitrary cloud models use cl100k.
- Does not add a default tokenizer, capability registry or auto-fallback.
- Does not register a production App retrieval callsite or expose Reranker through UI.
- Does not claim real Provider endpoint interoperability or Find N2 local Reranker support.
