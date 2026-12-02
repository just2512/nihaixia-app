# AI-SSE-LEADING-BOM-20261202 — Stage 3 SSE framing compatibility

> Status: IN_PROGRESS / isolated parser hardening
> Owner: Remote (SSE parser + focused regression); Remote (license inventory and execution ledger single-writer)
> Base: `master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Branch: `fix/ai-sse-leading-bom-master-8dcd6bb-20261202`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§5.1, 5.3, 14, 14.1, 15; Stage 3 Batch 1 SSE framing requirements in `docs/tasks/AI-CLOUD-TEXT-REASONING-TOKENROUTER-20261129.md`

## 1. Defect and scope

The existing SSE parser treats a UTF-8 BOM at the beginning of the byte stream as part of the first field name. A stream beginning with `BOM + data:` therefore fails to recognize the first data field and silently drops that event. SSE framing permits one UTF-8 BOM at the start of a stream; it is transport framing, not payload content.

This task strips exactly one leading BOM from the first decoded line, before field dispatch. It does not strip BOM-like characters from later lines or alter any payload data.

## 2. Owned paths

- `lib/services/ai_openai_sse_parser.dart`
- `test/ai_openai_sse_parser_test.dart`
- `docs/tasks/AI-SSE-LEADING-BOM-20261202.md`

No edits to the in-flight Stage 3 adapter PR #659 paths, Stage 2 Gateway/Coordinator, shared DTOs, HTTP transport, settings UI, Native runtime, DB schema, Architecture/Audit docs or Remote-owned metadata.

## 3. Regression

A byte-at-a-time stream splits the three UTF-8 BOM bytes across network chunks, followed by a normal CRLF `data:` event. The parser must emit one event with the exact payload.

Existing LF/CRLF, multiline data, UTF-8 code-point split, incomplete event, size-limit and malformed UTF-8 tests remain intact.

## 4. Explicit exclusions

No provider request, Gateway registration, retry, fallback, model capability claim, real provider credential, device trace or Find N2 acceptance.

## 5. Acceptance

Keep Draft until the exact final HEAD passes Branch validation (including changed tests), Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED/CANCELLED is not PASS. Remote registers only paths missing from the exact PR diff in `.reuse/dep5` and the Fork License inventory on this branch; no third-party metadata-owner slot exists. After merge, verify master Push CI.


## Rebase closeout — 2026-12-02

Rebased to post-#663 master `d4a82f6dbccd43ad195ddceb96117053708f411a`. The SSE parser and its regression test were already present in master and are modified by this PR; this rebase preserves their exact branch contents without duplicating their license registrations. The new task card is the only added path. All gates must rerun on this HEAD.
