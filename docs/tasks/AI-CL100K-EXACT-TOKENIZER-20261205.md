# AI-CL100K-EXACT-TOKENIZER-20261205 — Stage 6 Exact BPE foundation

> Status: IMPLEMENTATION IN PROGRESS
> Base: master@2594d3576babd6c82338adefee91f9586acbc716 (merged into branch via db08e62ce0ecd386a19c240fc3358af9228501b0)
> Branch: feat/ai-cl100k-exact-tokenizer-20261205
> Plan: ai-local-cloud-model-development-plan.md §14 Stage 6 and §15
> Scope: exact cl100k_base tokenizer implementation only; no automatic model/provider mapping and no production Reranker callsite.

## Implementation contract

- Implements the OpenAI `cl100k_base` BPE encoding using the pure-Dart `token_counter 1.0.0` package.
- Pins the official `cl100k_base.tiktoken` vocabulary as a packaged Flutter asset.
- Vocabulary SHA-256 is fixed to `223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7`; startup refuses any byte mismatch.
- Package archive version and SHA-256 are pinned in `pubspec.lock`; package runtime API uses `TokenCounter.loadVocab` and asserts `isExact == true`.
- Tokenizer identity is explicit: `cl100k_base`; revision is `token_counter-1.0.0+cl100k_base-sha256-223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7`.
- Reserved cl100k special-token literals in user/query/candidate text are rejected before counting; they are not silently reinterpreted as control tokens.
- No character-count estimate, heuristic mode, silent fallback, network download at runtime, model-name guessing or Provider-specific auto-selection is permitted.
- The service does not assume that arbitrary third-party models use cl100k_base. A ModelConfig must explicitly carry the matching tokenizer ID and revision before a Stage 6 adapter can bind it.

## Pinned upstream materials

- Dart package: `token_counter 1.0.0`, MIT, SDK constraint `^3.4.0`; compatible with the app's Dart `^3.13.0`.
- Pub archive SHA-256: `4b1855b62d64525abf83b09f2ae7f106cfaf65b358c844d47ae2e049141ecab2`.
- Vocabulary source: `https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken`.
- The vocabulary's bytes and SHA-256 are checked against OpenAI's public `tiktoken` encoding metadata. Upstream MIT notices are retained separately; third-party vocabulary content remains excluded from the Fork commercial grant.

## Acceptance

1. Exact SHA-256 check on loaded bytes.
2. Runtime asserts exact BPE mode, never heuristic.
3. Reference vectors: `antidisestablishmentarianism = 6`, `2 + 2 = 4 = 7`, `お誕生日おめでとう = 9`, empty input = 0.
4. Mismatched vocabulary bytes fail closed.
5. Flutter analyze and focused tokenizer test on the exact PR HEAD.
6. All five repository gates must be SUCCESS on the exact final PR HEAD; post-merge master Push CI must pass before the batch is complete.

## Explicit non-goals / remaining work

- No support claim for `o200k_base`, SentencePiece, Claude, Gemini, Llama or custom Provider tokenizers.
- No default tokenizer selection or inference from arbitrary model names.
- No Reranker request-builder interface implementation here because its exact Provider/Model binding contract is maintained in the separate Stage 6 request-builder PR.
- No Gateway registration, App retrieval callsite, live Provider request or Find N2 device acceptance is claimed. Those remain separate Stage 6 production call-chain slices.
