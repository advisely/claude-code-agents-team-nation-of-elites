# Known Issues

Open items and leftovers that a release found and did not fix. The list exists so
that they are picked up release by release and do not pile up unseen.

**Rules** (the full text is in [release-process.md](docs/rules/release-process.md)):

- When a release closes, everything it noticed and left unfixed gets a row here:
  review findings not fixed, checks that could not be run, risks accepted.
- When a release is planned, read this file first and take rows into its scope.
- The `release-cycle` lock does not finish a cycle until this file is committed with new content, or the owner is told that the cycle leaves nothing new open.
- A fixed row is deleted in the release that fixes it. The CHANGELOG keeps the history.
- Nothing private goes here: no secrets, machine paths, account names or other projects.
- An unfixed vulnerability is never written here in exploitable detail. Its row says "details given to the owner privately".

**Severity:** High = can lose data or cross an account boundary; Medium = wrong
result or a blocked run; Low = cosmetic, rare, or needs an unusual setup.

## Open

| ID | Area | Severity | Issue | Found |
|----|------|----------|-------|-------|
| KI-001 | Bash deploy | Medium | `configure_official_plugins` counts with `((installed++))`. At 0 that returns 1, so under `set -e` answering "y" to the first plugin ends the script before the summary and the `--strict` check. Only the interactive path. | v5.0.0 review |
| KI-002 | PowerShell deploy | Low | The empty-folder cleanup and the recursive listings (`Get-ChildItem -Recurse`) may enter a junction nested inside a managed skill folder on Windows PowerShell 5.1. Not confirmed; needs a Windows test. | v5.0.0 review |
| KI-003 | PowerShell deploy | Low | A failed backup exits the whole run, so with `-AllHomes` one install can stop the others. The Bash script records the failure and goes on. | v5.0.1 review |
| KI-004 | PowerShell deploy | Low | Run as SYSTEM, the repo cache has a predictable name in a shared TEMP folder, so another user can create it first and make the deploy stop. | v5.0.1 review |
| KI-005 | PowerShell tests | Low | The elevated rule is tested with `NOE_ASSUME_ELEVATED=1`, not from an elevated session with a second account. The file-symlink case is skipped without administrator rights. | v5.0.1 |
| KI-006 | Bash deploy | Medium | Never run on a real Mac. Portability is tested with tools that refuse the GNU options and with Bash 3.2 in a container. Leaving root's terminal through `perl` (no `setsid` on macOS) was checked by hand on Linux only. | v5.0.1 |
| KI-007 | Bash deploy | Low | The hand-over's 30-minute limit exists only where `timeout` is installed (not stock macOS). A named pipe planted as a manifest stalls that install until the limit, and a background process that keeps the output pipe open can outlast it. | v5.0.1 review |
| KI-008 | Bash deploy | Low | The owner check reads owners and mode bits, not POSIX ACLs. A directory of root's that an ACL lets another account write to is trusted. | v5.0.1 review |
| KI-009 | Bash deploy | Low | File descriptors above 2 that are open in root's shell reach the handed-over run. | v5.0.1 review |
| KI-010 | Bash deploy | Low | The staged copy for a hand-over is readable by the account's whole primary group. It holds only the source, so this matters only with a private `--repo-url`. | v5.0.1 review |
| KI-011 | Bash deploy | Low | `is_real_install` follows links as root. It reveals only whether a path exists, and only in root's own output. | v5.0.1 review |
| KI-012 | Bash deploy | Low | Output of a handed-over run is stripped of ESC and C0 control characters, not of C1 bytes (0x80-0x9f), which a few terminals honour. | v5.0.1 review |
| KI-013 | Deploy tests | Low | No automated test for `--all-homes` discovery, for the target `resolve_claude_dir` picks under `SUDO_USER`, or for a link that is swapped while the deploy runs (only fixed link chains are tested). | v5.0.1 review |
| KI-014 | `release-cycle` lock | Medium | An `approve scope:` line is read by rule of thumb. An ID followed by ` - `, `:` or `(` is approved unless the words after it refuse it, and that list of words is short. In a comma list, "all except V-2, V-3" approves V-3. Stricter would be "one exact ID or one exact title per line", which gives up `approve scope: V1 - and also ...`. Owner decision. | v5.0.1 review |
| KI-015 | Rule docs | Medium | The Opus 5.5 behaviour sections in `docs/rules/` have not been re-tested on Opus 5.6 / Sonnet 5.6; only the differences Anthropic documents were added. The lowest Claude Code version that resolves the aliases to 5.6 is unknown (`MIN_CLAUDE_VERSION` is still 2.1.293). | v5.0.1 |
| KI-016 | Hooks | Low | `hooks/hooks.json` prints "consider running /pr-ready" after every Write and Edit. | v5.0.0 |
| KI-017 | Names | Low | The gate agent `code-reviewer` has the same name as agents in some official plugins. The overlap check reports it at each deploy; the name is kept for now. | v5.0.0 |
| KI-018 | Migration | Low | A project that copied the v4 role names into its own CLAUDE.md still names retired agents. [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md) explains the change; the deploy does not look for it. | v5.0.0 |
| KI-019 | Workflow skills | Low | Only `release-cycle` records leftovers in `KNOWN_ISSUES.md`. `pr-ready`, `quick-fix`, `feature-workflow` and the `pipeline-*` skills do not; the two full-build pipelines still carry follow-ups to a `PLAN.md`. | v5.1.0 |
| KI-020 | Deploy scripts | Medium | The fixes made after the second review round of v5.0.1 (root's `HOME` and `TMPDIR`, link chains, passwords in proxy settings, the Windows own-profile rule) are covered by tests that fail on the earlier script, but no reviewer has read them: a release gets two review rounds. Review them first in the next release that touches the deploy scripts. | v5.0.1 |
| KI-021 | `release-cycle` hook | Medium | The hook matcher in `skills/release-cycle/SKILL.md` lists Edit, Write, NotebookEdit, Bash and PowerShell but not Monitor, although the lock script handles it. A commit, push or deploy started through Monitor would not be checked. Read, not reproduced. | v5.1.0 review |
| KI-022 | `release-cycle` lock | Low | Files edited at the close of a cycle and not committed before `finish` are stranded: once a cycle is finished the lock refuses the commit. `finish` checks this for `KNOWN_ISSUES.md` only; it could warn about every uncommitted file inside the scope. | v5.1.0 review |
| KI-023 | Repo | Low | There is no `SECURITY.md`, so a security row that says "details given to the owner privately" has no stated private reporting route for outside contributors. | v5.1.0 review |
| KI-024 | `release-cycle` lock | Low | The last small changes of v5.1.0, made after its one re-review (the uncommitted-file check under `finish --nothing-open`, two messages, where the security stop sits in the skill text), are covered by a test but were not read by a reviewer. | v5.1.0 |
