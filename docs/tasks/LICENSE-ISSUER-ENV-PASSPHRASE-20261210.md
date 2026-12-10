# License issuer environment passphrase support

- **Task ID:** `LICENSE-ISSUER-ENV-PASSPHRASE-20261210`
- **Base:** `master@a557a8a7ca8941bbae54c3a5f2e3d02559ec94ab`
- **Branch:** `fix/license-issuer-env-passphrase-20261210`
- **Owner:** Remote.
- **Reason:** the offline issuer's `issue` command used an interactive `getpass` prompt, which is not usable in the user's established non-interactive execution handoff. The operator already chose the local `YANJI_ISSUER_PASSPHRASE` environment-variable handoff.
- **Change:** the issue command reads `YANJI_ISSUER_PASSPHRASE` when present; an explicitly empty value fails closed. If absent, the existing hidden interactive prompt remains. New key generation continues to use its two-step interactive confirmation.
- **Security:** the passphrase is not printed, logged, written to files, added to CLI arguments, or stored in GitHub Secrets. The operator must set and clear the variable only in their own local terminal; environment variables may be visible to other processes running as the same user.
- **Tests:** environment value precedence, empty-value rejection without prompt fallback, and existing interactive fallback.
- **Non-goals:** no issuer key changes, no token protocol change, no client change, no payment/order model, no automatic signing, and no CI secret exposure.
- **Acceptance:** all five model-plan §15 PR gates on the exact final HEAD.
