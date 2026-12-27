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
| KI-025 | Review | Medium | The last fixes of v5.2.0 were made after its second and final review round and have had no independent review: the second-round changes to the approval reading and the commit check in the `release-cycle` lock; in the Bash deploy the cache that came from another address, the address shown after a failed clone, the control-character filter without perl and the `PERL*` cleanup; in the PowerShell deploy everything about elevated runs (private folder, git settings, `-RepoDir`), the exit code, plugin names, retired names and the `-ForceWipe` order. The same holds for the changes made after the simplify pass (a rename fix in the lock, and dead or repeated lines removed from both deploy scripts). Tests and CI on three systems cover them. | v5.2.0 |
| KI-026 | PowerShell deploy | Low | One hardening point for elevated runs from the v5.2.0 security review is not done. Details given to the owner privately. | v5.2.0 review |
| KI-027 | `release-cycle` lock | Low | The approval reading works from word lists. A refusal in words it does not know, inside the owner's own talk after an approved ID, is not recognised; the lock tells its reading back so the owner can correct it. | v5.2.0 review |
| KI-028 | `release-cycle` lock | Low | A file edited before the lock and only staged (`git add`) during the cycle passes `finish` and stays staged. | v5.2.0 review |
| KI-029 | Bash deploy | Low | Not run on a real BusyBox system, with real POSIX ACLs, or with a real git older than 2.32; those paths are tested with stand-in tools only. | v5.2.0 |
| KI-030 | Bash deploy, macOS | Low | On the macOS runner the cases that need `setpriv`, `timeout`, `/proc` or the util-linux `script` tool are skipped, so the descriptor check, the group-peer check, the two named-pipe cases and the answer-"y"-to-a-plugin case are not exercised there. The rest of the root hand-over runs and passes on macOS. | v5.2.0 |
| KI-031 | Bash deploy | Low | A process of the handed-over account that starts its own session survives the end of the run. | v5.0.1 review |
| KI-032 | Deploy scripts | Low | A secret written into the path of a mirror address cannot be told from a path and is not held back; the CHANGELOG says not to use such an address for a root deploy. | v5.2.0 |
| KI-033 | PowerShell tests | Low | Cases that need a session without elevation (a linked `skills` folder, `-ListHomes` and a linked home outside the profile, a cache from another address, a private-folder parent that an ordinary account owns) skip on the Windows runner, which is always elevated; they run only in a local run. The permission check on that parent folder has no test at all: it cannot be built without elevation. | v5.2.0 |
| KI-034 | PowerShell deploy | Low | Links inside the managed folders are no longer followed, so a retired agent file behind a linked folder under `agents` is not found or reported. An elevated run refuses a home in a folder that a cloud-sync client has replaced by placeholders. | v5.2.0 |
| KI-035 | Deploy tests | Low | The Bash suite has no case for a failed validation (exit 2). | v5.2.0 |
| KI-036 | Model notes | Low | `docs/rules/sdk-compliance.md` still carries a self-given compliance score, its server-tool list stops at the 5.5 generation, and its harness rows were not re-checked. Not measured for 5.6: long tasks, Opus delegation, effort levels. | v5.2.0 |
| KI-037 | Bash deploy | Low | A root run removes `GIT_*` and `PERL*` variables but otherwise starts its helper programs (`claude`, `semgrep`, `node`) with root's environment as it is, not from a clean one with a short allow-list. Whoever sets that environment already runs as root, so no account boundary is crossed. | v5.2.0 |
| KI-038 | PowerShell deploy | Low | A folder named with `-RepoDir` that holds a clone of another address is kept and updated from its own address, so the deploy installs that source and not the one in `-RepoUrl`; a warning says so. The Bash script clones into a private folder in that case and installs what `--repo-url` names. | v5.2.0 |
| KI-039 | PowerShell deploy | Low | An elevated run does not obey the user's own git settings, so a proxy or address rewrite that exists only there does not apply to it. | v5.2.0 |
| KI-040 | Deploy scripts | Low | A folder named with `--repo-dir` (`-RepoDir`) that is a clone of the right address is deployed as its working tree stands after a fast-forward: another branch or local changes in it are deployed too, and nothing compares it with the address's default branch. | v5.2.0 |
| KI-041 | Deploy scripts | Low | The closing line "Skills library detected: N skills available" counts every `SKILL.md` at any depth under the skills folder, so skills that other tools keep in sub-folders are counted too and N can be higher than the number of skill folders. | v5.2.0 deploy report |
| KI-042 | Review | Low | The mutation check of v5.2.0 covered only the lock and was made by hand (32 single changes), not with a mutation tool; the deploy scripts had none. The PowerShell suite did not run on PowerShell 7 without elevation. | v5.2.0 |
| KI-043 | Repository | Low | The owner decided on 2026-12-26 to leave one matter about the repository as it is. Details given to the owner privately. | v5.2.0 |
| KI-044 | Deploy scripts, lock | Low | Six findings of the v5.2.0 simplify pass were not applied, because they touch code that decides what a root or elevated run deletes: the repeated refusal blocks and the two kill branches of the hand-over in the Bash script; the repeated "regular file, root's alone, under N bytes" test there; the repeated file filter in the PowerShell script; the repeated `git diff` calls in the lock; and helpers written twice in the Bash test suite. | v5.2.0 simplify pass |
| KI-045 | release-cycle | High | The quality steps of `release-cycle` (happy, non-happy and edge-case tests, simplify, code review, security review, mutation tests, audit tools) are instructions only, so a run can leave one out. Owner's decision of 2026-12-26 for v5.3.0: the lock refuses to finish, tag or deploy until each step has recorded proof, and only the owner can approve skipping one. | owner, v5.2.0 |
| KI-046 | Pipeline skills | Medium | The three pipeline skills lack steps the owner keeps in their own copies (secret scan, migration lint, accessibility, docs and board sync, 24-hour cleanup, final summary) and have no way to read a local rules file, so a deploy replaces those copies. Owner's decision of 2026-12-26 for v5.3.0: the generic steps go into the toolkit, personal rules stay in a local file the skills read when it exists. | owner, v5.2.0 deploy report |
| KI-047 | Deploy scripts | Medium | A deploy replaces a skill that differs from every published version (the user's own edits) after backing it up and saying so, without stopping or asking. | v5.2.0 deploy report |
| KI-048 | Docs | Low | Model version numbers are written in `README.md` (alias table and footer), `SKILLS.md` and `docs/rules/orchestration.md`, so they need editing at each model release. Owner's decision of 2026-12-27: say "latest" or the alias wherever the version is only routing or branding text, and keep what needs an exact version (what an alias resolves to and since when, provider pins, notes on one model) in one dated reference place. | owner |
