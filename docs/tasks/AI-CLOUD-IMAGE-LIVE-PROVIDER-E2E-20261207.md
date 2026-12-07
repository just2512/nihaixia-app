# AI-CLOUD-IMAGE-LIVE-PROVIDER-E2E-20261207

- **Task:** `AI-CLOUD-IMAGE-LIVE-PROVIDER-E2E-20261207`
- **Owner:** Remote owns code, workflow, focused test, license records, PR and CI. Local owns Find N2 device execution/TRACE only.
- **Base:** `master@a4702a256b2d3677521bf40da350f82c2d5cdd66`.
- **Scope:** make the existing manual `task=image` workflow perform one real Provider request instead of running the mocked adapter unit suite.
- **Implementation:** add an opt-in harness over the existing `AiCloudImageAppRuntime`, existing `ai_access` + AI switch, existing Provider consent, Vault and Gateway. The harness sends one synthetic 1x1 PNG, performs Provider `/responses/input_tokens` preflight and one `/responses` generation call, and records only endpoint/method metadata.
- **Configuration:** requires only HTTPS Base URL, API Key and Model ID. `contextWindowTokens` is deliberately null; no context-window Secret or max-output Secret is required (the test uses a bounded 256 output-token config).
- **Boundary:** no new Provider/Runtime/Gateway/Vault/authorization path; no user image or real personal data; no default regression network request; no automatic retry/fallback.
- **Acceptance:** CI five gates must pass on this exact PR HEAD. Real Provider execution remains MISSING until the manual workflow is explicitly dispatched with `task=image`, `confirm_live_provider_call=yes`, and this exact target SHA. Find N2 remains a separate Local acceptance task.
