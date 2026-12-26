# Security Policy

## Reporting a vulnerability

Report it privately, not in a public issue or pull request:

1. Open the repository's **Security** tab on GitHub.
2. Choose **Report a vulnerability** (GitHub private vulnerability reporting).
3. Say what is affected (a deploy script, the `release-cycle` lock, a skill or a gate agent), the version or commit, and how to reproduce it.

Only the maintainers see the report. You will get an answer there, and credit in the release notes if you want it.

## What counts

- The deploy scripts (`scripts/deploy_agents.sh`, `scripts/deploy_agents.ps1`): writing outside a Claude folder, acting on another account's files, leaking a credential, running code from a place another account controls.
- The `release-cycle` scope lock: a way to edit, commit, push or deploy outside the locked scope without the owner's approval.
- A skill or gate agent whose instructions lead Claude to a harmful action.

The scope lock is a guard against drift during a release, not a security boundary against a hostile local user.

## Supported versions

Fixes go into the latest release. Older releases are not patched; redeploy the current one.

## Open security items

[KNOWN_ISSUES.md](KNOWN_ISSUES.md) lists what is still open. A row for an unfixed vulnerability never holds the detail: it says "details given to the owner privately", and the detail is in a private report as above.
