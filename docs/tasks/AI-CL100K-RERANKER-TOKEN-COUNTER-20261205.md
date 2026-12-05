# AI-CL100K-RERANKER-TOKEN-COUNTER-20261205 — Stage 6 production counter binding

> Status: IMPLEMENTATION IN PROGRESS
> Base branch: `feat/ai-cl100k-exact-tokenizer-20261205`
> Base SHA: `e6ad11fd003e8b8279af257bdc64a870e0a38aac` (merged into branch via `508833043c57c4b4d8e78db29c3b350ceb0b9305`)
> Owner: Remote / Stage 6 Cloud Reranker token binding
> Plan: `docs/ai-local-cloud-model-development-plan.md` §14 Stage 6 and §15
> Dependencies: PR #713 exact `AiCl100kBaseTokenizer`; PR #709 existing `AiRerankerTokenCounter` and `AiTokenizerModelBinding` contracts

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

## Non-goals

- Does not infer that arbitrary cloud models use cl100k.
- Does not add a default tokenizer, capability registry or auto-fallback.
- Does not register a production App retrieval callsite or expose Reranker through UI.
- Does not claim real Provider endpoint interoperability or Find N2 local Reranker support.
