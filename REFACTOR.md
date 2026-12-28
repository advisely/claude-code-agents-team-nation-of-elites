# Refactor Map

A map of the codebase and of what each part has been through: simplify, code
review, security review, tests of the happy, non-happy and edge-case paths, and
failure handling. It shows where a pass is still owed, so the work can be planned
block by block and no part is assumed covered.

**Rules**

- A cell changes only with proof: a review report, a test run, a commit. No proof, no "Full".
- When a release closes, the rows it touched are updated with the date and the version.
- This file says what was *looked at*. What was *found and left open* goes in
  [KNOWN_ISSUES.md](KNOWN_ISSUES.md); what *shipped* goes in [CHANGELOG.md](CHANGELOG.md).
- Nothing private goes here, and no unfixed vulnerability in exploitable detail.

**Reading a cell**

| Cell | Meaning |
|------|---------|
| **Full** | The whole block went through it |
| **Changed lines** | Only the lines a release changed went through it; the rest of the block did not |
| **By design** | The handling is written and partly tested, but no pass looked for gaps |
| **None on record** | Nothing in this repository shows it was done |
| n/a | Does not apply to this kind of file |

Last full update: **2026-12-26, v5.2.0**. Before v5.2.0 no release recorded which
blocks its reviews covered, so earlier passes count as "None on record".

Partial update: **2026-12-27, v5.3.0**. The rows marked v5.3.0 are new or were touched by it and are measured as they stand now. The line ranges of the other rows are those of v5.2.0: v5.3.0 moved them and did not measure them again (KI-060).

## 1. `release-cycle` lock (`skills/release-cycle/scripts/scope.mjs`, 762 lines since v5.3.0)

Tests: `scope.test.mjs`, 74 tests, and 6 property tests in `tests/lock/`, run on Linux and Windows (macOS until v5.2.0; taken out of CI in v5.3.0, KI-030).

| Block | Lines | Touched in v5.2.0 | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|-------|-------------------|----------|--------|----------|--------------|------------------|-----------|
| L1 State, roadmap reading, globs | 1-152 | 0 of 152 | None on record | None on record | None on record | Tested, not mutation-checked | By design (unreadable repo is refused) | none |
| L2 Audit and uncommitted-work checks | 153-190 | 31 of 38 | Changed lines | Changed lines | Changed lines | Tested and mutation-checked | By design | 2026-12-26, v5.2.0 |
| L3 Commands (lock, start, widen, done, block, status, audit, finish) | 191-319 | 9 of 129 | Changed lines | Changed lines | Changed lines | Tested, not mutation-checked | By design | 2026-12-26, v5.2.0 (9 lines) |
| L4 Owner approvals (`approve scope:`, `unlock scope`) | 320-404 | 75 of 85 | Changed lines | Changed lines | Changed lines | Tested and mutation-checked (every list word) | By design (fails closed, tested) | 2026-12-26, v5.2.0 |
| L5 Edit guard | 405-429 | 0 of 25 | None on record | None on record | None on record | Tested, not mutation-checked | By design | none |
| L6 Bash guard (commit, push, tag, deploy) | 430-511 | 6 of 82 | Changed lines | Changed lines | Changed lines | Tested; mutation-checked for the changed lines | By design | 2026-12-26, v5.2.0 (6 lines) |
| L7 Hook entry | 512-534 | 0 of 23 | None on record | None on record | None on record | Tested | By design (fails closed, tested) | none |
| L8 Quality steps: proofs, freshness, what is still owed (new in v5.3.0) | 207-272, with `prove` and the checks in `done` and `finish` in 273-441 | all | Reviewed, 3 findings open (KI-058) | Full, with a design review by three lenses first; fixes read by the coordinator only | Full; fixes not re-reviewed (KI-058) | Tested (each new test fails on v5.2.0) and mutation-checked with Stryker on the decision lines (KI-042) | Fails closed, tested (an unreadable path is never "proven") | 2026-12-27, v5.3.0 |
| L9 Owner skips, and the guard's reading of tags, releases, deploys and message text (v5.3.0 changes inside L4 and L6) | within 442-762 | changed lines only | Changed lines | Changed lines; 4 later findings open (KI-049) | Changed lines; KI-049, KI-050 open | Tested; not mutation-checked | Fails closed for approvals; lenient for look-only commands (KI-049) | 2026-12-27, v5.3.0 |

## 2. Bash deploy (`scripts/deploy_agents.sh`, 2371 lines since v5.3.0)

Tests: `scripts/test-deploy.sh`, 55 cases; 426 checks as root locally, 231 as a user
and 422 as root on Linux, 214 and 402 on macOS. No line-coverage tool measures it.

| Block | Lines | Touched in v5.2.0 | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|-------|-------------------|----------|--------|----------|--------------|------------------|-----------|
| B1 Options, helpers, cleanup traps | 1-222 | 79 of 222 | Changed lines | Changed lines | Changed lines | Tested; no case for exit code 2 | By design (`set -euo pipefail`, traps) | 2026-12-26, v5.2.0 |
| B2 Finding installs, choosing targets | 223-363 | 30 of 141 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 |
| B3 Cache path safety, clone and update | 364-559 | 81 of 196 | Changed lines | Changed lines; last fixes not reviewed | Changed lines; last fixes not reviewed | Tested | By design | 2026-12-26, v5.2.0 |
| B4 Deploying agents and skills, manifest, backups | 560-841 | 21 of 282 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 (21 lines) |
| B5 Overlap check | 842-1114 | 42 of 273 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 (42 lines) |
| B6 After-deploy checks (plugins, versions, provider pins, CLAUDE.md, retired names) | 1115-1479 | 80 of 365 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 |
| B7 Path trust for root runs (links, ACLs, owners) | 1480-1769 | 190 of 290 | Changed lines | Changed lines | Changed lines | Tested; not on real BusyBox, ACLs or old git | By design | 2026-12-26, v5.2.0 |
| B8 Root hand-over to another account | 1770-2020 | 161 of 251 | Changed lines; 2 findings deferred | Changed lines | Changed lines | Tested; some cases skip on macOS | By design (time and size limits) | 2026-12-26, v5.2.0 |
| B9 Main flow, exit codes | 2021-2161 | 59 of 141 | Changed lines | Changed lines | Changed lines | Tested | By design (exit codes 0 to 4) | 2026-12-26, v5.2.0 |
| B10 Locally edited skills: fingerprints, published list, the stop and its two flags (new in v5.3.0) | 636-761, and the checks in `deploy_skills`, `deploy_to_target`, the hand-over and `main` | all | Reviewed, 2 findings open (KI-058) | Full | Full (1 Medium fixed, 3 Low open: KI-055) | Tested as root on Linux (cases fail on v5.2.0); decision lines mutation-checked (KI-042); non-root in CI; never run on macOS (KI-030) | Fails closed without a hash tool, tested; exit code 5 | 2026-12-27, v5.3.0 |

## 3. PowerShell deploy (`scripts/deploy_agents.ps1`, 2107 lines since v5.3.0)

Tests: `scripts/test-deploy.ps1`; 310 checks elevated on Windows PowerShell 5.1 and
PowerShell 7 in CI, 275 without elevation locally (5.1 only). No line-coverage tool.

| Block | Lines | Touched in v5.2.0 | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|-------|-------------------|----------|--------|----------|--------------|------------------|-----------|
| P1 Parameters, finding installs, output | 1-223 | 45 of 223 | Changed lines | Changed lines | Changed lines | Tested | By design (`ErrorActionPreference Stop`) | 2026-12-26, v5.2.0 |
| P2 Native calls and git safety | 224-370 | 70 of 147 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 |
| P3 Cache path, links, tree operations | 371-544 | 139 of 174 | Changed lines | Changed lines | Changed lines | Tested; links not followed when elevated | By design | 2026-12-26, v5.2.0 |
| P4 Manifest, managed paths, run state | 545-671 | 59 of 127 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 |
| P5 Overlap check | 672-985 | 65 of 314 | Changed lines; 1 finding deferred | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 (65 lines) |
| P6 CLAUDE.md, checkout and retired-name checks | 986-1089 | 104 of 104 | Full | Full | Full | Tested | By design | 2026-12-26, v5.2.0 |
| P7 Elevated runs (private folder, permissions, environment) | 1090-1352 | 178 of 263 | Changed lines | Changed lines; last fixes not reviewed | Changed lines; last fixes not reviewed; 1 point open | Tested; the permission check has no test | By design | 2026-12-26, v5.2.0 |
| P8 Deploy to one install | 1353-1631 | 31 of 279 | Changed lines | Changed lines | Changed lines | Tested | By design | 2026-12-26, v5.2.0 (31 lines) |
| P9 Validation and main flow | 1632-1947 | 31 of 316 | Changed lines | Changed lines | Changed lines | Tested | By design (exit codes 0 to 4) | 2026-12-26, v5.2.0 (31 lines) |
| P10 Locally edited skills: fingerprints, published list, the stop and its two switches (new in v5.3.0) | 631-738, and the checks in section 4 of the deploy and in the main flow | all | Reviewed | Full, by reading | Full, by reading | Tested on Windows PowerShell 5.1 without elevation (cases fail on v5.2.0); PowerShell 7 in CI; decision lines mutation-checked (KI-042); no elevated case (KI-056) | Exit code 5 | 2026-12-27, v5.3.0 |

## 4. Tests, CI and check scripts

| Block | Size | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|------|----------|--------|----------|--------------|------------------|-----------|
| Lock tests (`scope.test.mjs`) | 867 lines, 74 tests | None on record | Changed lines | n/a | Checked by Stryker on the lock's proof decisions (v5.3.0) and by 32 hand mutations (v5.2.0) | n/a | 2026-12-27, v5.3.0 |
| Lock property tests (`tests/lock/scope.property.test.mjs`) | 6 properties | Full (new file) | Full, two rounds | Full | Reviewed so that no property passes without checking anything | n/a | 2026-12-27, v5.3.0 |
| `scripts/mutation-check.mjs` and its tests | 310 lines, 23 tests | Full (new file) | Full, two rounds | Full, two rounds | Tested; its verdict logic mutation-checked with Stryker (KI-042) | Exit codes 0, 1, 2; refuses root | 2026-12-27, v5.3.0 |
| `scripts/gen-published-skills.sh` | 97 lines | Reviewed, 1 finding open (KI-058) | Full | Full | Tested through the Bash suite and CI (`--check`) | Refuses odd skill names and trees with links | 2026-12-27, v5.3.0 |
| Bash suite (`test-deploy.sh`) | 1643 lines, 502 checks | Changed lines; 2 findings deferred | Changed lines | n/a | Its KI-047 cases were the test of a mutation check of the deploy (v5.3.0) | n/a | 2026-12-27, v5.3.0 |
| PowerShell suite (`test-deploy.ps1`) | 1434 lines | Changed lines | Changed lines, by reading | n/a | Its KI-047 cases were the test of a mutation check of the deploy (v5.3.0), which showed that the suite ended green after an error that skipped its remaining cases (fixed); 6 cases skip under elevation | A case that stops the run now fails it | 2026-12-28, v5.3.0 |
| CI workflow (`.github/workflows/tests.yml`) | 119 lines | Full (new file in v5.2.0) | Full; v5.3.0 changes reviewed | Full (pinned actions, no stored credentials) | Runs on every script, test and skill change; `npm test` and the PowerShell linter since v5.3.0 | Job time limits | 2026-12-27, v5.3.0 |
| `check-version-consistency.sh` | 66 lines | None on record | None on record | None on record | No tests of its own | None on record | none (last changed v4.2.0) |
| `verify-consolidation.sh` | 97 lines | None on record | None on record | None on record | No tests of its own | None on record | none (last changed v5.0.0) |

## 5. Gate agents and skills (Markdown: instructions, not code)

For these, "simplify" means trimmed and de-duplicated text, "review" means the
content was checked for accuracy, "paths tested" means the procedure was run end to
end, and "failure handling" means it says what to do when a step fails.

| Block | Files | Simplify | Review | Security | Paths tested | Failure handling | Last content change |
|-------|-------|----------|--------|----------|--------------|------------------|---------------------|
| Gate agents (`code-reviewer`, `cyber-sentinel`) | 2 | None on record | None on record | None on record | Smoke-tested after each deploy; used for real in every review | None on record | v5.0.0 |
| `release-cycle` (skill text) | 1 | None on record | Changed lines | Changed lines | Used for v5.0.0 to v5.3.0; since v5.3.0 the lock asks for proof of each quality step | Stop conditions written; the quality steps are enforced by the lock, the rest is not | v5.3.0 |
| Pipelines (`pipeline-quality`, `pipeline-full-build-cloud`, `-desktop`) | 3 | None on record | Changed lines | Changed lines | The shell block of Step 4d run in throwaway repositories (8 cases, v5.3.0); no end-to-end run on record (KI-059) | "NOT RUN" rule written; none audited | v5.3.0 |
| Small workflows (`pr-ready`, `quick-fix`, `feature-workflow`) | 3 | None on record | Changed lines | Changed lines | None on record | None on record | v5.2.0 |
| `council-of-experts` | 3 | None on record | None on record | None on record | Used in earlier cycles; not recorded | None on record | v5.0.0 |
| Audit skills (`security-audit`, `semgrep-sast`, `silent-failure-audit`) | 3 | None on record | None on record | None on record | None on record | n/a | v5.0.0 |
| Pattern skills changed in v5.0.x (16: antd, crypto-defi, django, financial-trading, github-actions, go, java, kubernetes, laravel, nextjs, pytest, rails, react, tailwind, terraform, vue) | 16 | None on record | None on record | None on record | n/a | n/a | v5.0.0 / v5.0.1 |
| Pattern skills not changed since v3 (8: express, fastapi, humanizer, nodejs, python, typescript, vite, zustand) | 8 | None on record | None on record | None on record | n/a | n/a | v3.2.0 / v3.8.1 |
| Manifests (`plugin.json`, `marketplace.json`) | 2 | n/a | Version check at every release | n/a | n/a | n/a | v5.2.0 |
| Rules and guides (`CLAUDE.md`, `docs/rules/`, `README.md`, `SKILLS.md`, `SECURITY.md`, `MIGRATION_GUIDE.md`) | 11 | CLAUDE.md kept under 15 KB | Changed lines. Docs sweep of 2026-12-28: one independent fact-check of the diff against the scripts and the old files; its findings were fixed, the fixes were not checked again | n/a | n/a | n/a | Docs sweep of 2026-12-28 (after v5.3.0, not a release) |

One pass covered every tracked file on 2026-12-26 (v5.2.0): a search for secrets
(gitleaks, Trivy) and for private names and addresses. It found none in the release.

## 6. Where a pass is owed

1. **Whole-block passes.** Every review, security review and simplify pass on record
   covered only changed lines. No block of the lock or of the two deploy scripts has had a
   whole-block pass except P6. L1, L5 and L7 of the lock have had none at all.
2. **Failure handling.** No block has had a pass that looks for silent failures, swallowed
   errors or unplanned exits; the handling is by design only.
3. **Measured path coverage.** The suites are large, but nothing measures which lines they
   reach. Since v5.3.0 a mutation tool exists for the lock and for the deploy scripts, and
   is run on the decision logic a release changes, not on whole files (KI-042).
4. **Fixes made after the last review round** of v5.2.0 (B3, P7, lock L2 and L4, the
   simplify changes) have had no independent review.
5. **The two check scripts** every release relies on have no tests and no review on record.
6. **Skills.** The pipelines and small workflows have never been run end to end on record,
   and 8 pattern skills have not been looked at since v3.
7. **Gate agents.** The two files every review depends on have had no review of their own
   since v5.0.0.

## 7. Order of work (agreed with the owner on 2026-12-27)

Each step is its own release cycle. A step is done when its cells above are updated
with proof. Models: `sonnet` writes fixes and tests; `opus` does the review, security
and failure-handling passes; `council-of-experts` for the design in step 1 and for any
disputed finding.

**Owner's addition of 2026-12-28:** the next release is v5.4.1 (there is no v5.4.0) and takes two items first: KI-064 (the lock must not be silently off when Node is missing), then KI-062 (`release-cycle` creates and keeps a `REFACTOR.md` in every project). The steps below keep their order after it.

1. **Done on 2026-12-27 (v5.3.0; KI-045, KI-046, KI-047):** the lock enforces the quality
   steps and only the owner can approve skipping one; the owner's pipeline sections go
   into the toolkit; the deploy stops before replacing a locally edited skill. First,
   so that every later step runs under enforcement. The same release pulled the
   audit tools of steps 2 and 5 forward (Stryker, fast-check, a mutation check for the
   deploy scripts, a PowerShell linter): those steps no longer have to add them.
2. **The lock, whole file:** full review, security review and failure-handling pass
   (L1, L5 and L7 have had none), and a mutation tool in place of the hand check.
3. **Failure-handling pass of both deploy scripts,** the root and elevated blocks first
   (B7, B8, P7).
4. **Whole-block review and security review** of the deploy blocks v5.2.0 mostly left
   untouched (B4, B5, B6, P5, P8, P9), and of the fixes made after its last review
   round (KI-025).
5. **Measured coverage:** line coverage and a mutation tool in the gate for the lock
   and both deploy suites.
6. **The two check scripts and the two gate agents:** tests and a review of their own.
7. **Skills:** the pipelines and small workflows run end to end; the six deferred
   simplify findings (KI-044); the 8 pattern skills not looked at since v3.
