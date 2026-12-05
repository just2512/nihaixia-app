# AI-HYBRID-EVIDENCE-RANKING-POLICY-20261204 - Stage 7 Batch 9

> Status: IN_PROGRESS / isolated deterministic ranking wrapper implemented; exact post-#708 rebased PR CI pending
> Owner: Remote (policy, tests and task card; shared metadata/PR and CI); Local (device TRACE only)
> Base: clean master base `master@9cd33b8b525d13ebef044d9e96cab54772c63445` after PR #708
> Plan: `docs/ai-local-cloud-model-development-plan.md` ??7.3 steps 8-9, 8.2, 13.4, 14 Stage 7 and 15

## Scope

Provide a deterministic composition policy for existing legacy candidates and already-ranked `AI_EMBEDDING_VECTOR` candidates. This is a pure policy seam only. It is not registered in `AssistantKnowledgeContextBuilder` and does not alter current default retrieval.

## Contract

- When no Embedding candidates are present, return the existing `SourceAwareLegacyEvidenceRanker` result unchanged, including its strategy ID, diagnostics, per-source limits and golden order.
- For mixed input, invoke the unchanged legacy ranker only on legacy-method candidates and carry its KEEP/DROP reasons forward unchanged.
- Preserve the original combined candidate order. Vector candidates already arrive in cosine-ranked order; the policy does not calculate or infer scores, confidence, fusion weights or thresholds.
- Accept only `retrievalMethod=AI_EMBEDDING_VECTOR` with `matchBasis=EMBEDDING_SIMILARITY`, App-data identity, non-empty exact `sourceVersion`, `chunkId`, resolvable local backlink and non-empty verification state.
- Deduplicate only the same exact `(sourceId, sourceVersion, chunkId)` within vector results. Conflicting identity for one chunkId fails closed. It does not guess duplicate matches between legacy snippets and versioned vector chunks when the legacy source version/locator cannot prove identity.
- Preserve each candidate's verificationStatus and source provenance. Ranking never promotes verification or treats cosine similarity as factual confidence.
- No additional score threshold, weighted fusion or hard-coded topK/source cap is added. The query service's selected-model/token input limits and bounded topK remain authoritative.
- The policy returns an auditable RankedEvidenceSet with reason-coded decisions and an explicit no-score-fusion diagnostic.

## Explicit exclusions

- No mutation of `SourceAwareLegacyEvidenceRanker`, its constants or its tests; no AssistantKnowledgeContext call site or default Core-2 retrieval wiring.
- No text/context budget change, Reranker or Provider call, UI, schema or DB migration.
- No automatic fallback to legacy ranking after a configured Embedding failure. Caller must pass a truthful partial/unknown state or stop; it cannot present the absence of a vector batch as a completed vector-ranked response.
- Stage 5 Local Embedding engine remains OBSERVED / PASS (6/6) on its exact bound code/APK/model evidence. This policy and the query composition have no new device result. Local Reranker remains MISSING / UNKNOWN.

## Automated coverage

- Legacy-only result matches `SourceAwareLegacyEvidenceRanker` exactly.
- Mixed legacy/vector stream preserves original input order for kept candidates and legacy decisions/reasons.
- Cosine vector order is preserved with no score/confidence field.
- Exact duplicate vector chunks are dropped once; conflicting source/version for the same chunkId fails.
- Missing version/chunk/backlink, wrong matchBasis, invalid App-data identity or blank verification state fail closed.
- Unknown legacy retrieval method continues to drop under the existing legacy policy.
- No default retrieval callsite exists in this batch.

## Acceptance

- Exact targeted Flutter tests/analyzer and all five PR gates must pass on the exact final HEAD; SKIPPED is not PASS.
- This branch was clean-restacked onto current master after #707 and #708 merged. It contains only the Batch 9 policy, its focused tests and task metadata; it does not duplicate the mapper or Cloud query service. All five gates must pass on this exact final HEAD.
- This ranking policy is not production-complete until a separate bounded App callsite integration proves existing knowledge goldens and new vector retrieval together.


## Post-PR #708 clean baseline ? 2026-12-05

- Rebuilt from exact current `master@9cd33b8b525d13ebef044d9e96cab54772c63445`. The original Stage 7 Batch 9 policy commit was cherry-picked alone; no Batch 7/8 code or deleted-path diff is carried forward.
- Branch: `feat/ai-hybrid-evidence-ranking-post-708-20261205`. Exact-HEAD CI is pending and must be run fresh; prior branch CI is historical only.
- The policy remains isolated and unregistered in `AssistantKnowledgeContextBuilder`. Production App callsite integration remains a separate batch and must preserve existing knowledge goldens.
- Find N2 Stage 5 Local Embedding remains OBSERVED / PASS 6/6 on its bound engine trace; this policy has no new device claim.
