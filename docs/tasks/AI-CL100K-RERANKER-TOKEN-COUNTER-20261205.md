# AI-CL100K-RERANKER-TOKEN-COUNTER-20261205 — Stage 6 production counter binding

> Status: IMPLEMENTED ON STACKED BRANCH; PR #709 dependency and exact-HEAD CI pending
> Base branch: `feat/ai-cloud-reranker-pipeline-post-708-20261205`
> Base SHA: `6648409c97d10fdde29052de551aeda32bb38968` (current PR #709 HEAD; parent remains Draft)
> Owner: Remote / Stage 6 Cloud Reranker token binding
> Plan: `docs/ai-local-cloud-model-development-plan.md` §14 Stage 6 and §15
> Dependencies: merged PR #713 exact `AiCl100kBaseTokenizer`; PR #709 current `AiRerankerTokenCounter` and `AiTokenizerModelBinding` contracts. Do not retarget this branch to master until #709 is merged; then restack this slice alone on the actual latest master and rerun all five required gates.

## Scope

Provide the production implementation of the existing request-builder token-counter interface. This PR does not change the request builder, Reranker adapter, Gateway, model configuration schema, task selection or the Stage 7 retrieval path.

## Contract

- Implements `AiRerankerTokenCounter` through the exact `AiCl100kBaseTokenizer`.
- Requires a resolved, explicit, enabled Cloud Reranker selection.
- Builds and retains the existing full `AiTokenizerModelBinding`, including task/runtime/Provider/base URL/protocol/model-config/model identifier/fingerprint/tokenizer identity.
- Refuses missing, UNKNOWN or mismatched tokenizer ID/revision and any other tokenizer family. No model-name guessing, Provider auto-mapping or fallback.
- Counting delegates to the pinned exact BPE service. Exact counter errors propagate to the existing request builder, which fails closed before dispatch.
- The existing Builder continues to compare the full Provider/Model/tokenizer tuple for every request.

## Execution evidence

- First exact `work/**` diagnostic on `f2e02b71c030450fa5300ed610a89694a4887539`: Fork License SUCCESS; Branch validation FAILED in static analysis because the tokenizer identity getters are static but were accessed through the tokenizer instance. Four diagnostics were in `lib/services/ai_cl100k_reranker_token_counter.dart`; the 475 info-level repository notices were not the failure cause.
- Correction commit `89034fa69e75605b85f5df3d27f8a88ed422ccaa` accesses identity getters through `AiCl100kBaseTokenizer` while retaining instance-based exact token counting. It is pushed to both this PR branch and the corresponding `work/**` diagnostic branch; fresh exact-HEAD CI is required.
- The `work/**` workflow marks full Flutter regression and Android arm64/JVM as SKIPPED by event condition. These are not PASS and the five required PR gates remain pending until the slice is cleanly based on master after #709 merges.

## Acceptance

1. Matching model binding is accepted and exact cl100k counts are passed through.
2. Missing, UNKNOWN, wrong tokenizer ID or wrong revision is rejected.
3. Disabled, non-Reranker or non-explicit task selection is rejected.
4. Provider ID and model fingerprint remain part of the immutable binding.
5. Keep the PR Draft while its #709 base is Draft; the stacked branch must contain only the five task-owned paths over the exact #709 base.
6. After #709 merges, restack this slice alone onto the actual latest master and require all five repository CI gates to report SUCCESS on the exact final PR HEAD.
7. Post-merge master Push CI passes before declaring this slice closed.

## Stack boundary

- This branch is intentionally based on `feat/ai-cloud-reranker-pipeline-post-708-20261205@6648409c97d10fdde29052de551aeda32bb38968` because the request-builder/tokenizer-binding interfaces are supplied by PR #709 and are not on master yet.
- The dependency's request builder, adapter, gateway, model binding and tests are inherited from the parent branch and are not re-added to this slice's diff.
- Keep this PR Draft until #709 is integrated. After integration, cherry-pick only the counter implementation/test/task/license delta onto the actual latest master, with no force push and no duplicated parent diff.

## Non-goals

- Does not infer that arbitrary cloud models use cl100k.
- Does not add a default tokenizer, capability registry or auto-fallback.
- Does not register a production App retrieval callsite or expose Reranker through UI.
- Does not claim real Provider endpoint interoperability or Find N2 local Reranker support.
