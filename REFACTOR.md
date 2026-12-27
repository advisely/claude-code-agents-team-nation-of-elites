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

## 1. `release-cycle` lock (`skills/release-cycle/scripts/scope.mjs`, 534 lines)

Tests: `scope.test.mjs`, 34 tests, run on Linux, macOS and Windows.

| Block | Lines | Touched in v5.2.0 | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|-------|-------------------|----------|--------|----------|--------------|------------------|-----------|
| L1 State, roadmap reading, globs | 1-152 | 0 of 152 | None on record | None on record | None on record | Tested, not mutation-checked | By design (unreadable repo is refused) | none |
| L2 Audit and uncommitted-work checks | 153-190 | 31 of 38 | Changed lines | Changed lines | Changed lines | Tested and mutation-checked | By design | 2026-12-26, v5.2.0 |
| L3 Commands (lock, start, widen, done, block, status, audit, finish) | 191-319 | 9 of 129 | Changed lines | Changed lines | Changed lines | Tested, not mutation-checked | By design | 2026-12-26, v5.2.0 (9 lines) |
| L4 Owner approvals (`approve scope:`, `unlock scope`) | 320-404 | 75 of 85 | Changed lines | Changed lines | Changed lines | Tested and mutation-checked (every list word) | By design (fails closed, tested) | 2026-12-26, v5.2.0 |
| L5 Edit guard | 405-429 | 0 of 25 | None on record | None on record | None on record | Tested, not mutation-checked | By design | none |
| L6 Bash guard (commit, push, tag, deploy) | 430-511 | 6 of 82 | Changed lines | Changed lines | Changed lines | Tested; mutation-checked for the changed lines | By design | 2026-12-26, v5.2.0 (6 lines) |
| L7 Hook entry | 512-534 | 0 of 23 | None on record | None on record | None on record | Tested | By design (fails closed, tested) | none |

## 2. Bash deploy (`scripts/deploy_agents.sh`, 2161 lines, 85 functions)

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

## 3. PowerShell deploy (`scripts/deploy_agents.ps1`, 1947 lines, 71 functions)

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

## 4. Tests, CI and check scripts

| Block | Size | Simplify | Review | Security | Paths tested | Failure handling | Last pass |
|-------|------|----------|--------|----------|--------------|------------------|-----------|
| Lock tests (`scope.test.mjs`) | 457 lines, 34 tests | None on record | Changed lines | n/a | Checked by 32 hand mutations of the lock | n/a | 2026-12-26, v5.2.0 |
| Bash suite (`test-deploy.sh`) | 1415 lines, 55 cases | Changed lines; 1 finding deferred | Changed lines | n/a | No mutation check | n/a | 2026-12-26, v5.2.0 |
| PowerShell suite (`test-deploy.ps1`) | 1225 lines | Changed lines | Changed lines | n/a | No mutation check; 6 cases skip under elevation | n/a | 2026-12-26, v5.2.0 |
| CI workflow (`.github/workflows/tests.yml`) | 81 lines | Full (new file) | Full | Full (pinned action, no stored credentials) | Runs on every script change | Job time limits | 2026-12-26, v5.2.0 |
| `check-version-consistency.sh` | 66 lines | None on record | None on record | None on record | No tests of its own | None on record | none (last changed v4.2.0) |
| `verify-consolidation.sh` | 97 lines | None on record | None on record | None on record | No tests of its own | None on record | none (last changed v5.0.0) |

## 5. Gate agents and skills (Markdown: instructions, not code)

For these, "simplify" means trimmed and de-duplicated text, "review" means the
content was checked for accuracy, "paths tested" means the procedure was run end to
end, and "failure handling" means it says what to do when a step fails.

| Block | Files | Simplify | Review | Security | Paths tested | Failure handling | Last content change |
|-------|-------|----------|--------|----------|--------------|------------------|---------------------|
| Gate agents (`code-reviewer`, `cyber-sentinel`) | 2 | None on record | None on record | None on record | Smoke-tested after each deploy; used for real in every review | None on record | v5.0.0 |
| `release-cycle` (skill text) | 1 | None on record | Changed lines | Changed lines | Used for v5.0.0 to v5.2.0; its quality steps are not enforced | Stop conditions written, not enforced | v5.2.0 |
| Pipelines (`pipeline-quality`, `pipeline-full-build-cloud`, `-desktop`) | 3 | None on record | Changed lines | Changed lines | None on record | "NOT RUN" rule written; none audited | v5.2.0 |
| Small workflows (`pr-ready`, `quick-fix`, `feature-workflow`) | 3 | None on record | Changed lines | Changed lines | None on record | None on record | v5.2.0 |
| `council-of-experts` | 3 | None on record | None on record | None on record | Used in earlier cycles; not recorded | None on record | v5.0.0 |
| Audit skills (`security-audit`, `semgrep-sast`, `silent-failure-audit`) | 3 | None on record | None on record | None on record | None on record | n/a | v5.0.0 |
| Pattern skills changed in v5.0.x (16: antd, crypto-defi, django, financial-trading, github-actions, go, java, kubernetes, laravel, nextjs, pytest, rails, react, tailwind, terraform, vue) | 16 | None on record | None on record | None on record | n/a | n/a | v5.0.0 / v5.0.1 |
| Pattern skills not changed since v3 (8: express, fastapi, humanizer, nodejs, python, typescript, vite, zustand) | 8 | None on record | None on record | None on record | n/a | n/a | v3.2.0 / v3.8.1 |
| Manifests (`plugin.json`, `marketplace.json`) | 2 | n/a | Version check at every release | n/a | n/a | n/a | v5.2.0 |
| Rules and guides (`CLAUDE.md`, `docs/rules/`, `README.md`, `SKILLS.md`, `SECURITY.md`, `MIGRATION_GUIDE.md`) | 11 | CLAUDE.md kept under 15 KB | Changed lines | n/a | n/a | n/a | v5.2.0 |

One pass covered every tracked file on 2026-12-26 (v5.2.0): a search for secrets
(gitleaks, Trivy) and for private names and addresses. It found none in the release.

## 6. Where a pass is owed

1. **Whole-block passes.** Every review, security review and simplify pass on record
   covered only changed lines. No block of the lock or of the two deploy scripts has had a
   whole-block pass except P6. L1, L5 and L7 of the lock have had none at all.
2. **Failure handling.** No block has had a pass that looks for silent failures, swallowed
   errors or unplanned exits; the handling is by design only.
3. **Measured path coverage.** The suites are large, but nothing measures which lines they
   reach, and only the lock has a mutation check (by hand, changed logic only).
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

1. **v5.3.0, decided earlier (KI-045, KI-046, KI-047):** the lock enforces the quality
   steps and only the owner can approve skipping one; the owner's pipeline sections go
   into the toolkit; the deploy stops before replacing a locally edited skill. First,
   so that every later step runs under enforcement.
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
