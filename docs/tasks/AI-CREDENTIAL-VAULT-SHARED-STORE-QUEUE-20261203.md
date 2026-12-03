# AI-CREDENTIAL-VAULT-SHARED-STORE-QUEUE-20261203 — serialize by storage scope

> Status: IN_PROGRESS / isolated Vault concurrency correction
> Owner: Remote
> Base: master \`c60e960c401fdd1eafe5358d9b1de04100e324f8\`
> Branch: \`fix/ai-credential-vault-shared-store-serialization-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 10, 14, 14.1, 15

## Problem

The Vault's Windows storage backend requires serialized read/write/delete operations across Vault instances. The existing production implementation correctly uses one process-local queue, but sharing that queue with injected test stores lets one Widget test's pending FakeAsync future affect unrelated test stores. The attempted instance-local test queue avoided that isolation issue but broke the existing cross-instance concurrency contract when two Vaults shared the same injected store.

## Change

- Keep one shared queue for all production Vault instances and the platform credential namespace.
- Use an identity-keyed \`Expando\` queue for injected test storage objects.
- Different test storage objects therefore have independent queues; Vault instances that share one injected storage object still serialize.
- Queue failures are normalized on the tail so one failed operation does not poison later operations.

## Tests

- Preserve the existing cross-instance concurrency test (two Vault instances, one storage object; max concurrent backend operations must remain 1).
- Add a blocking-store regression proving an unrelated injected storage object can complete while another store's first read remains blocked.
- Existing Vault lifecycle, malformed-reference, failed-write/read/delete, and secret-redaction tests remain unchanged.

## Boundary

No UI, Gateway, Repository, schema, credential format, storage namespace, Native or device changes. In particular, the Stage 8 Settings UI PR must not carry changes to \`lib/services/ai_credential_vault.dart\`; this Vault behavior is maintained in this independent PR.

## Acceptance

Keep Draft until Branch validation including the changed Vault tests, Flutter regression, Android arm64/JVM, PR required gate and Fork License all succeed on the exact final HEAD. Production Windows/device secure-store behavior still requires its existing runtime/device evidence and is not established by the injected storage tests.
