# Refactor map

What each part of this codebase has been through, and where a pass is still owed.
The form comes from [`refactor-template.md`](skills/release-cycle/refactor-template.md);
the `release-cycle` skill keeps it up to date.

| File | Holds | Never holds |
|------|-------|-------------|
| [CLAUDE.md](CLAUDE.md) | Links to the two files below | Rows, findings, history |
| [KNOWN_ISSUES.md](KNOWN_ISSUES.md) | What is open: found and not fixed. The row goes when it is fixed | What was looked at |
| `REFACTOR.md` | What was looked at, when, and what is owed | A defect's description: the cell names its `KI` ID |

**Rules**

- A cell changes only from a proof the release cycle recorded, or another report or run you can point to. No proof, no **Full**.
- Name a block by its file and functions, never by line numbers: those go stale with the next change.
- When a block changes, its older **Full** cells get `changed since <version>`, unless the new pass covered the whole block again.
- No secrets, nothing private, and no detail of an unfixed vulnerability. A security issue whose details are withheld is not named on a block.
- Past about 50 KB, move each section to `docs/refactor/<section>.md` and keep the rules, a line per section and "Where a pass is owed" here.

**Reading a cell:** `<scope>, <date>, <version>`. To keep the tables readable, this map writes the version only:
v5.2.0 is 2026-12-26, v5.3.0 is 2026-12-27, v5.4.1 is 2026-12-28, v5.4.2 is 2026-12-31.

| Scope | Meaning |
|-------|---------|
| **Full** | The whole block went through it |
| **Changed lines** | Only the lines a release changed went through it |
| **Cases** | This map only: the suite has cases for the block, but no pass checked that this kind of path is covered |
| **None on record** | Nothing shows it was done |
| n/a | Does not apply to this kind of code |

**Columns:** Risk is High when the block can lose data or cross an account boundary, otherwise Normal.
Failure handling means a pass that looked for swallowed errors and false success. Performance is n/a throughout:
these are command-line tools and text. Each row names the main functions of its block, not every helper.

Last update: **2026-12-31, v5.4.2**. Before v5.2.0 no release recorded what its reviews covered.

## 1. `release-cycle` lock (`skills/release-cycle/scripts/scope.mjs`)

Tests: `scope.test.mjs` and the property tests in `tests/lock/`, on Linux and Windows.

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **State, roadmap, paths**: `repoAt`, `load`, `save`, `beat`, `hookSilent`, `needHook`, `hookState`, `blobAt`, `recordGap`, `checkGlobs`, `editableGlobs`, `knownIds`, `readRoadmap`, `findItem`, `rowsPassedOver` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.1, without those of KI-062 (KI-068) | None on record | n/a |
| **Audit**: `audit`, `uncommittedInScope`, `hashOf`, `hashesOf` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | Changed lines, v5.2.0 | None on record | n/a |
| **Commands**: `lock`, `start`, `widen`, `prove`, `done`, `block`, `status`, `audit`, `finish` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.1, without those of KI-062 (KI-068) | None on record | n/a |
| **The owner's words**: `onPrompt`, `readApproval`, `readPicks`, `onSkip`, `onMore`, `onUnlock` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.2.0 | None on record | n/a |
| **Edit guard**: `canonical`, `onEdit` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | None on record | None on record | n/a |
| **Command guard**: `guardedSteps`, `commitsUnstaged`, `callsScriptOddly`, `onBash`, `onlyLooks`, `withoutHeredocs`, `withoutMessages`, `interpreted`, `pushesTag` | Normal | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | None on record | n/a |
| **Hook entry**: `hook`, and the hook lines in `SKILL.md` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2; KI-067 open | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | None on record | None on record | n/a |
| **Quality steps**: `owesMutation`, `owesResult`, `provenOn`, `workIsElsewhere`, `isWork`, `changedIn`, `changedBy`, `close`, `unproven`, `verdict`, `stepVerdict`, `gateVerdict`, `gaps`, `unready`, `evidence` | Normal | Full, v5.3.0, changed lines v5.4.2; KI-058 open | Full, v5.3.0, changed lines v5.4.2; KI-058 open | Full, v5.3.0, changed lines v5.4.2; KI-058 open | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.4.2 | Changed lines, v5.3.0; KI-042 open, KI-068 open | None on record | n/a |
| **Goal limits**: `roundsFrom`, `rounds`, `stalled`, `reviewLines`, `reviewsUsed`, `reviewOwner`, `startsReview`, `onReview` | Normal | Full, v5.4.2 | Full, v5.4.2; KI-070 open | Full, v5.4.2 | Full, v5.4.2 | Full, v5.4.2 | Full, v5.4.2 | None on record | None on record | n/a |

## 2. Bash deploy (`scripts/deploy_agents.sh`)

Tests: `scripts/test-deploy.sh`, as a user and as root on Linux.

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **Options, helpers, cleanup**: `has_ctrl`, `require`, `git`, `owner_of`, `uid_of`, `cleanup_temp`, `cleanup_temp_stage` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Finding installs**: `discover_claude_homes`, `probe`, `is_real_install`, `report_homes`, `resolve_claude_dir`, `set_target_paths` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Cache, clone and update**: `assert_safe_cache_path`, `backup_path`, `public_url`, `clone_or_update_repo` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0; KI-025 open | Changed lines, v5.2.0; KI-025 open | Cases | Cases | Cases | None on record | None on record | n/a |
| **Deploying agents and skills**: `managed_agent_path`, `write_manifest`, `managed_skill_name`, `sanitize_target`, `deploy_agents`, `deploy_skills` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0; KI-054 open | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Overlap check**: `check_overlaps`, `scan_plugin_dir`, `report_plugin`, `plugin_enabled_state`, `frontmatter_name` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **After-deploy checks**: `check_claude_version`, `check_node_version`, `check_semgrep`, `check_provider_pins`, `validate_install`, `check_claude_md`, `check_retired_names` | Normal | Changed lines, v5.4.1 | Changed lines, v5.4.1; KI-066 open | Changed lines, v5.4.1; KI-066 open | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | None on record | n/a |
| **Path trust for root**: `physical_path`, `paths_through_links`, `acl_grants_write`, `open_to_others`, `foreign_component`, `controlling_user`, `may_run` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Hand-over to another account**: `deploy_as_owner`, `stage_copy`, `strip_c1`, `close_extra_fds` | High | Changed lines, v5.2.0; KI-044 open | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Main flow**: `main`, `select_targets`, `deploy_to_target`, `note_failure` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Locally edited skills**: `skill_print`, `skill_is_edited`, `find_local_edits`, `report_local_edits`, `write_skill_prints` | High | Full, v5.3.0; KI-058 open | Full, v5.3.0 | Full, v5.3.0 | Cases | Cases | Cases | Changed lines, v5.3.0; KI-042 open | None on record | n/a |

## 3. PowerShell deploy (`scripts/deploy_agents.ps1`)

Tests: `scripts/test-deploy.ps1`, elevated in CI (Windows PowerShell 5.1 and PowerShell 7), without elevation locally (5.1).

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **Parameters, finding installs**: `Get-ClaudeHomes`, `Test-RealInstall`, `Show-ClaudeHomes`, `Resolve-ClaudeDir`, `Set-TargetPaths` | Normal | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Native calls, git safety**: `Invoke-Native`, `Get-SafeDirectoryArgs`, `Set-EmptyGitHome`, `Test-VersionOk`, `Test-GitRepo`, `Get-PublicUrl` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Cache path, links, trees**: `Assert-SafeCachePath`, `Get-TreeItems`, `Remove-Tree`, `Copy-Tree`, `Remove-LinksInTheWay`, `Backup-Path` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0; KI-034 open | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Manifest, managed paths**: `Write-Manifest`, `Read-Manifest`, `Test-ManagedPath`, `Test-InOwnProfile`, `Get-LinkOnTheWay` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Overlap check**: `Invoke-OverlapCheck`, `Find-PluginOverlaps`, `Get-PluginEnabledState`, `Get-FrontmatterName`, `Test-SameTree` | Normal | Changed lines, v5.2.0; KI-044 open | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Checkout and retired names**: `Test-ClaudeMd`, `Test-ToolkitCheckout`, `Test-OwnInstall`, `Test-RetiredNames` | Normal | Full, v5.2.0 | Full, v5.2.0 | Full, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Elevated runs**: `Get-CacheDoubt`, `New-PrivateCache`, `Select-CacheDir`, `Set-RunVariable`, `Protect-ElevatedEnvironment` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0; KI-025 open | Changed lines, v5.2.0; KI-025 open | Cases | Cases; KI-033 open | Cases | None on record | None on record | n/a |
| **Deploy to one install**: `Invoke-DeployToTarget` | High | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Changed lines, v5.2.0 | Cases | Cases | Cases | None on record | None on record | n/a |
| **Validation and main flow**: `Invoke-ValidateTarget` and the script body, with the Claude Code and Node checks | Normal | Changed lines, v5.4.1 | Changed lines, v5.4.1; KI-066 open | Changed lines, v5.4.1; KI-066 open | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | Changed lines, v5.4.1 | None on record | n/a |
| **Locally edited skills**: `Get-SkillPrint`, `Find-LocalEdits`, `Show-LocalEdits`, `Write-SkillPrints` | High | Full, v5.3.0 | Full, v5.3.0, by reading | Full, v5.3.0, by reading | Cases | Cases; KI-056 open | Cases | Changed lines, v5.3.0; KI-042 open | None on record | n/a |

## 4. Tests, CI and check scripts

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **Lock tests** `scope.test.mjs` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2 | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| **Lock property tests** `tests/lock/scope.property.test.mjs` | Normal | Full, v5.3.0, changed since v5.4.2 | Full, v5.3.0, changed since v5.4.2 | Full, v5.3.0, changed since v5.4.2 | n/a | n/a | n/a | n/a | n/a | n/a |
| **Mutation check** `scripts/mutation-check.mjs` | High | Full, v5.3.0 | Full, v5.3.0 | Full, v5.3.0; KI-057 open | Cases | Cases | Cases | Changed lines, v5.3.0; KI-042 open | None on record | n/a |
| **Fingerprint list** `scripts/gen-published-skills.sh` | Normal | Full, v5.3.0; KI-058 open | Full, v5.3.0 | Full, v5.3.0 | Cases | Cases | None on record | None on record | None on record | n/a |
| **Bash suite** `scripts/test-deploy.sh` | Normal | Changed lines, v5.4.1; KI-044 open | Changed lines, v5.4.1 | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| **PowerShell suite** `scripts/test-deploy.ps1` | Normal | Changed lines, v5.4.1 | Changed lines, v5.4.1 | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| **CI** `.github/workflows/tests.yml` | Normal | Full, v5.2.0, changed since v5.3.0 | Changed lines, v5.3.0 | Changed lines, v5.3.0 | n/a | n/a | n/a | n/a | None on record | n/a |
| **Version check** `scripts/check-version-consistency.sh` | Normal | None on record | None on record | None on record | None on record | None on record | None on record | None on record | None on record | n/a |
| **Consolidation check** `scripts/verify-consolidation.sh` | Normal | None on record | None on record | None on record | None on record | None on record | None on record | None on record | None on record | n/a |

## 5. Gate agents, skills and guides (text)

Here "review" means checked for accuracy, and "tests" means the procedure was run. Mutation does not apply.

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **Gate agents** `code-reviewer`, `cyber-sentinel` | Normal | None on record | None on record | None on record | Cases | None on record | None on record | n/a | None on record | n/a |
| **`release-cycle` text** `SKILL.md`, `refactor-template.md` | Normal | Changed lines, v5.4.2 | Changed lines, v5.4.2; KI-072 open | Changed lines, v5.4.2 | Cases | None on record | None on record | n/a | None on record | n/a |
| **Pipelines** `pipeline-quality`, `pipeline-full-build-cloud`, `pipeline-full-build-desktop` | High | None on record | Changed lines, v5.3.0 | Changed lines, v5.3.0 | Cases; KI-059 open | None on record | None on record | n/a | None on record | n/a |
| **Small workflows** `pr-ready`, `quick-fix`, `feature-workflow` | Normal | None on record | Changed lines, v5.2.0 | Changed lines, v5.2.0 | None on record | None on record | None on record | n/a | None on record | n/a |
| **`council-of-experts`** | Normal | None on record | None on record | None on record | None on record | None on record | None on record | n/a | None on record | n/a |
| **Audit skills** `security-audit`, `semgrep-sast`, `silent-failure-audit` | Normal | None on record | None on record | None on record | None on record | None on record | None on record | n/a | n/a | n/a |
| **Pattern skills last changed in v5.0.x** (16) | Normal | None on record | None on record | None on record | n/a | n/a | n/a | n/a | n/a | n/a |
| **Pattern skills not changed since v3** (8: `express`, `fastapi`, `humanizer`, `nodejs`, `python`, `typescript`, `vite`, `zustand`) | Normal | None on record | None on record | None on record | n/a | n/a | n/a | n/a | n/a | n/a |
| **Manifests** `plugin.json`, `marketplace.json` | Normal | n/a | Version check at every release | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| **Rules and guides** `CLAUDE.md`, `docs/rules/`, `README.md`, `SKILLS.md`, `SECURITY.md`, `MIGRATION_GUIDE.md` | Normal | None on record | Changed lines, v5.4.1; KI-061 open | n/a | n/a | n/a | n/a | n/a | n/a | n/a |

One search of every tracked file for secrets (gitleaks, Trivy) and private names ran on 2026-12-26 (v5.2.0) and found none.

## Where a pass is owed

High risk first. A line is not a task until the owner puts it on the roadmap or approves it.

1. **Failure handling, everywhere.** No block has had a pass that looks for silent failures.
   First the High blocks: path trust, hand-over and deploying (Bash); elevated runs, trees and deploy to one install (PowerShell).
2. **Whole-block review and security review** of every High block except "Locally edited skills" and the mutation check.
   The fixes that KI-025 lists (last round of v5.2.0, in both deploy scripts and the lock) have had no independent review.
3. **The lock:** only the goal limits have a whole-block pass that still holds. The edit guard has had one on its changed lines only.
4. **Mutation of the High blocks** of both deploy scripts: only the logic that v5.3.0 and v5.4.1 changed has had it.
   In the lock, the lines of KI-062 (KI-068) and those of v5.4.2 have not.
5. **Test completeness:** every "Cases" cell. No tool measures which lines the deploy suites reach.
6. **The two check scripts** every release relies on have no tests and no review.
7. **Text:** the pipelines and small workflows run end to end (KI-059); the gate agents; the 8 pattern skills not looked at since v3.

## Order of work (agreed with the owner on 2026-12-27)

Each step is its own release cycle. A step is done when its cells above are updated
with proof. Models: `sonnet` writes fixes and tests; `opus` does the review, security
and failure-handling passes; `council-of-experts` for any disputed finding.
v5.4.1 came in between with KI-064 and KI-062, by the owner's decision of 2026-12-28, and
v5.4.2 with the goal limits of the lock, by the owner's decision of 2026-12-31.

1. **Done on 2026-12-27 (v5.3.0):** the lock enforces the quality steps, the owner's pipeline
   sections, the stop before a locally edited skill is replaced, and the audit tools.
2. **The lock, whole file:** owed 3, with its share of owed 1 and 2 and the mutation tool in place of the hand check.
3. **Failure handling of both deploy scripts:** owed 1, the root and elevated blocks first.
4. **Whole-block reviews of the deploy scripts:** owed 2, starting with the blocks v5.2.0 mostly left untouched.
5. **Measured coverage and mutation in the gate** for the lock and both deploy suites: owed 4 and 5.
6. **The check scripts and the gate agents:** owed 6, and the gate agents of owed 7.
7. **Skills:** the rest of owed 7, and the six deferred simplify findings (KI-044).
