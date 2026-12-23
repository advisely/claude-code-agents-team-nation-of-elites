# Changelog

All notable changes to the Nation of Elites multi-agent system will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2026-12-22] - Scope Lock Allowlist (v4.4.3)

### Fixed
- `release-cycle`: a command that names the lock script must run one of its known
  subcommands. Everything else is refused, however it is quoted or redirected.
- A commit, push, tag, or deploy is refused when the command mentions anything
  that can aim git at another repo, index, or configuration (`GIT_DIR`,
  `--git-dir`, `core.worktree`), wherever it appears and from any folder.
- Only `git switch -c <name>` and `git checkout -b <name>` with no start point may
  share a command with a commit or push.

### Changed
- `skills/release-cycle/scripts/` (`scope.mjs`, `scope.test.mjs`); version in
  `.claude-plugin/plugin.json` and `README.md`.

## [2026-12-22] - Scope Lock Hardening, Second Pass (v4.4.2)

### Fixed
- The `release-cycle` hook also refuses calls that hide the word `hook` behind a
  variable, quotes, or a glob.
- Staging inside `bash -c` counts for a commit outside it, and the reverse.
- `git commit` options are checked against a list of safe ones, so
  `--pathspec-from-file` and unknown options count as unstaged content.
- Commands that change content and ship it in one go (`git merge x && git push`)
  must be run as separate commands.
- Commits and pushes with `--git-dir`, `--work-tree`, `GIT_DIR`, or
  `GIT_INDEX_FILE` are refused; use `git -C <folder>`.

### Changed
- `skills/release-cycle/scripts/` (`scope.mjs`, `scope.test.mjs`) and `SKILL.md`;
  version in `.claude-plugin/plugin.json` and `README.md`.

## [2026-12-22] - Scope Lock Hardening (v4.4.1)

A review of v4.4.0 found ways around the `release-cycle` scope lock. If you
installed v4.4.0, update.

### Fixed
- The hook could be run by hand to fake a user approval. Such calls are denied,
  and the skill pre-approves only the named subcommands instead of any argument.
- One command could stage and commit out-of-scope files before the lock saw them
  (`git add -A && git commit`, `git commit -a`). It is denied while files outside
  the scope are changed.
- Commits, pushes, and deploys inside `bash -c`, `eval`, `xargs`, `if`, `$(...)`,
  a full path to git, or after `--git-dir` were not recognized.
- Edits through a symlink are checked against the real file.
- Edits inside `.git` are denied.

### Notes
- The lock still guards against drift, not against a determined attempt to get
  around it: a script written during the cycle can still run git itself.

### Changed
- `skills/release-cycle/` (`SKILL.md`, `scripts/scope.mjs`,
  `scripts/scope.test.mjs`); version in `.claude-plugin/plugin.json` and
  `README.md`.

## [2026-12-22] - Release Cycle Skill with a Scope Lock (v4.4.0)

Long release sessions drift: work starts on items nobody prioritized, or that are
not on the roadmap at all. This release adds a skill that runs one release and
enforces its scope with a hook, not only with instructions.

### Added
- **`release-cycle` skill** (`skills/release-cycle/`: `SKILL.md`,
  `scripts/scope.mjs`, `scripts/scope.test.mjs`). Started by the user with
  `/release-cycle [priorities]`; Claude cannot start it on its own. Skill count
  34 → **35**.
  - **Lock:** accepts only open rows of the roadmap as committed at `HEAD`. Refuses
    done, frozen, deferred, and unlisted items. Passing over an earlier open row
    needs a stated reason.
  - **Hook:** denies edits outside the active item's files, and commits, pushes,
    tags, and deploys that contain out-of-scope files. Covers Bash and PowerShell.
  - **User control:** only a user message (`approve scope: <ID>`, `unlock scope`)
    changes the scope. After `finish`, work stops until the user writes again.
  - **Self-report:** `status` says whether the hook is really running.

### Notes
- Needs Node 18+ and git. The scope tests pass on Linux and on native Windows.
- The lock guards against drift; it is not a security boundary. File writes made
  through a shell command are caught at the next commit, push, tag, or deploy.
- Claude Code's docs do not say whether skill hooks also run inside subagents, so
  the skill has the lead audit each subagent's diff.
- Starting the skill authorizes deploying the locked items once the gate passes.
  Edit section 4 of `SKILL.md` to approve each deploy yourself.
- The skill gives council seats the `fable` alias, which overrides the per-seat
  models in `council-of-experts` for that cycle only.

### Changed
- Skill counts and version in `README.md`, `CLAUDE.md`, `SKILLS.md`,
  `docs/rules/skills-integration.md`, `docs/rules/orchestration.md`,
  `.claude-plugin/plugin.json`, and `.claude-plugin/marketplace.json`.

## [2026-10-07] - Claude Haiku 5.5 Alignment & Council of Experts (v4.3.0)

Claude Haiku 5.5 (`claude-haiku-5-5`) was released today, the successor to Haiku
4.5. From Claude Code v2.1.293 the `haiku` alias resolves to it on the Anthropic
API. It costs $0.10/$0.50 per Mtok at prompts up to 100K tokens ($0.50/$2.50
above), 20× less per token than Sonnet 5.5, with 1M context and 128K output. It
scores 39.2% on Terminal-Bench 4.0 against Sonnet 5.5's 70.6%, so it joins the
workforce as a per-call tool, not a tier. The roster stays **21 `opus` / 53
`sonnet` / 0 `haiku`**. This release also adds `council-of-experts`, the standard
way to convene a review panel.

### Added
- **`council-of-experts` skill** (`skills/council-of-experts/`: `SKILL.md`,
  `panels.md`, `templates.md`). It picks 3-5 roster agents by artifact type (11
  panel rows). Members give independent first opinions in parallel, then one
  targeted cross-critique round covers disputed items, then the chair writes a
  ranked verdict with recorded dissent. It runs in the main session, not as an
  agent, with three user checkpoints. Review is read-only. It replaces ad-hoc
  "council of experts" prompting. Skill count 33 → **34**.
- **Haiku 5.5 per-invocation rules** (`orchestration.md` → *Haiku 5.5
  per-invocation*). Leads pass `model: haiku` on the Agent call for read-only
  sweeps, log/CI/diff digests, bulk extraction or classification, and council
  pre-reads. Never for edits, mutating commands, customer-facing text, or
  security or architecture calls.
- `sdk-compliance.md`: `haiku` row in the model table, a Claude Haiku 5.5 section
  (price, benchmarks, effort, five SDK breaking changes vs Haiku 4.5, forced
  `tool_choice` accepted, no server-side refusal fallback, escalation, steering),
  and **re-test criteria** that must be met before any agent moves to `haiku` in
  frontmatter.
- `chief-operations-orchestrator`: a per-call Haiku routing rule and a rule to
  convene reviews through `council-of-experts`.

### Changed
- **`scripts/verify-consolidation.sh`**: AC1 asserted exactly 33 skills (the v4.0.0
  consolidation count) and broke on the first new skill. It now checks a floor of
  33 and leaves the exact count to `check-version-consistency.sh`.
- **Haiku policy reversed from "never" to "per invocation only".** No agent or
  skill sets `model: haiku` in frontmatter, and no agent sets `effort:`.
- **Third-party providers need a third pin.** `haiku` stays Haiku 4.5 on Bedrock,
  Vertex, Foundry, and Claude Platform on AWS. Set
  `ANTHROPIC_DEFAULT_HAIKU_MODEL=claude-haiku-5-5` (Bedrock
  `anthropic.claude-haiku-5-5`). The variable also sets the model for Claude Code
  background functionality.
- **Deploy preflight** (`scripts/deploy_agents.sh`, `scripts/deploy_agents.ps1`):
  the minimum Claude Code version is now 2.1.293, and the scripts warn when a
  third-party provider runs without `ANTHROPIC_DEFAULT_HAIKU_MODEL`.
- `standards.md`: the `model: haiku` row and the frontmatter alias comment now
  read "per-invocation only".
- `thinking-policies.md`: Haiku 5.5 effort note (default `medium` in Claude Code,
  thinking can't be turned off).
- `orchestration.md`: harness table covers 2.1.181 – 2.1.293 with a Haiku 5.5 row.
- `sdk-compliance.md`: Sonnet 5.5 cache reads are now $0.10 since the Haiku 5.5
  launch.
- `CLAUDE.md`: model and tier policy names all three aliases, Claude Code ≥
  v2.1.293, the per-invocation Haiku rule, the Haiku pin, 34 skills, and
  `council-of-experts` as the standard panel.
- `README.md`: version 4.3.0, Claude Haiku 5.5 badge and capability row, skill
  counts 34, `council-of-experts` in the skills list, footer.
- `SKILLS.md`, `skills-integration.md`: `council-of-experts` in the workflow skills
  and the agent-skill map.
- `release-process.md`: the model-release pattern notes that a new model can
  enter per invocation before it enters frontmatter.
- `plugin.json`, `marketplace.json`: version 4.3.0, descriptions name Claude Haiku
  5.5 and 34 skills, keyword `haiku-5-5`.

### Notes
- Resolves the v4.2.0 note that Haiku 5.5 was "announced for the coming weeks".
- SDK users calling Haiku 5.5 directly: `budget_tokens`, non-default sampling
  parameters, and assistant prefill now return 400. See `sdk-compliance.md`.
- Haiku 5.5's new tokenizer emits about 30% more tokens for the same text, so the
  per-task saving is smaller than the per-token price suggests.

### Files Changed
- `.claude-plugin/marketplace.json`
- `.claude-plugin/plugin.json`
- `CHANGELOG.md`
- `CLAUDE.md`
- `README.md`
- `SKILLS.md`
- `agents/07_Orchestrators/Chief_Operations_Orchestrator.md`
- `docs/rules/orchestration.md`
- `docs/rules/release-process.md`
- `docs/rules/sdk-compliance.md`
- `docs/rules/skills-integration.md`
- `docs/rules/standards.md`
- `docs/rules/thinking-policies.md`
- `scripts/deploy_agents.ps1`
- `scripts/deploy_agents.sh`
- `scripts/verify-consolidation.sh`
- `skills/council-of-experts/SKILL.md` (new)
- `skills/council-of-experts/panels.md` (new)
- `skills/council-of-experts/templates.md` (new)

## [2026-09-28] - Claude Sonnet 5.5 Alignment (v4.2.0)

Claude Sonnet 5.5 (`claude-sonnet-5-5`) was released today. From Claude Code
v2.1.284 the `sonnet` alias resolves to it on the Anthropic API, so the `sonnet`
agents moved without a frontmatter sweep. It keeps Sonnet 5's price ($2/$10 per
Mtok, cache reads $0.20), 1M context, and 128K output, generates output more than
30% faster, and costs up to ~30% less per task. It is near-Opus on agentic coding,
knowledge work, and computer use. Opus 5.5 is now exactly 2× Sonnet 5.5 per token.

### Changed
- **Targeted tier moves (opus → sonnet).** `documentation-specialist`,
  `translation-localization-specialist`, `social-media-strategist`, and
  `lead-generation-specialist` now run on `sonnet`. The roster is now 21 `opus` /
  53 `sonnet`. Judgment roles stay on `opus`, and the borderline agents kept there
  have documented re-test criteria in `sdk-compliance.md`. This resolves the
  v4.1.0 note that the sonnet/opus split was "due for an eval-based review" when
  Sonnet 5.5 landed.
- **Third-party providers need a pin.** The `sonnet` alias does not move on
  Bedrock, Vertex, Foundry, or Claude Platform on AWS (Sonnet 4.5 / 4.6 there), so
  the moved agents would regress. Set `ANTHROPIC_DEFAULT_SONNET_MODEL`.
- **Effort guidance covers both tiers.** Claude Code defaults to `medium` for Opus
  5.5 and Sonnet 5.5, and the roster still sets no `effort:` frontmatter. Sonnet
  5.5 at `medium` beat Sonnet 5 at `high` on most agentic coding evals.
- `sdk-compliance.md`: the Sonnet 5 section becomes a Sonnet 5.5 section, with the
  model table, third-party pinning, the tier-move table and re-test criteria, five
  breaking changes for SDK users (`between_tools` thinking floor, forced
  `tool_choice` rejected, preserved-thinking read matrix, computer-use toolset,
  advisor pairings), progress-update `thinking` blocks, and steering notes.
- `orchestration.md`: Sonnet 5.5 steering notes (tier routing, `opusplan`,
  check-ins, reviewer sprawl, verification at `low`, mid-turn messages in Agent
  Teams, third-party pinning) and harness rows for 2.1.284.
- `standards.md`: model aliases, `effort:` guidance, and the `opus` row updated;
  Sonnet 5.5 migration notes added.
- `thinking-policies.md`: effort defaults and the thinking-can't-be-disabled note
  now cover Sonnet 5.5.
- `construction-ai-orchestrator`: SDK example pins `claude-sonnet-5-5`.
- `CLAUDE.md`, `README.md`: Sonnet 5.5 section, badge, capability row, roster tier
  labels, and version bumped to 4.2.0. The "coming soon" note in the Opus 5.5
  section is removed.
- `plugin.json`, `marketplace.json`: version 4.2.0, descriptions name Claude
  Sonnet 5.5, keyword `sonnet-5-5`.

### Added
- `chief-operations-orchestrator`: tier-routing rule, a keep-working line against
  Sonnet 5.5 check-ins, and a no-reviewer-sprawl line for `xhigh`/`max` briefs.
- `documentation-specialist`, `translation-localization-specialist`,
  `lead-generation-specialist`, `social-media-strategist`: a *Stop at Scope*
  heuristic against unrequested additions.
- `business-development-manager`, `lead-generation-specialist`,
  `market-intelligence-analyst`, `proposal-architect`, `social-media-strategist`:
  a *Check Current Sources* heuristic so research is searched, not recalled.

### Release & Deploy
- **`CLAUDE.md` is now a pointer file** (16.7 KB → 4.9 KB). The Opus 5.5, Sonnet 5.5,
  Cowork, `/loop`, and subagent-feature sections already lived in `docs/rules/`, so
  they were cut. What remains is identity, the rule index, a compact model and tier
  policy, and links. The official-plugin list moved to `docs/rules/orchestration.md`,
  next to its agent-plugin mapping.
- **New `docs/rules/release-process.md`**: the maintainer release checklist
  (consistency, script parse checks, roster, tag + GitHub release, local deploy
  verification) and a lessons-learned table covering v4.0.0 through v4.2.0.
- **Deploy preflight (`scripts/deploy_agents.sh`, `scripts/deploy_agents.ps1`).**
  Both scripts now warn, without failing, when Claude Code is older than 2.1.284.
  Below that version the `sonnet` and `opus` aliases resolve to older models. They
  also warn when Bedrock, Vertex, or Foundry is selected without
  `ANTHROPIC_DEFAULT_SONNET_MODEL` (plus `ANTHROPIC_DEFAULT_OPUS_MODEL` on Foundry)
  and print the export line to add. Both results appear in the completion summary.
- **Shellcheck clean.** Fixed the seven pre-existing warnings: unguarded `cd` in
  both check scripts, an unquoted `@{u}`, and three unused variables in
  `deploy_agents.sh`.
- **Backfilled releases.** v4.1.0 and v4.1.1 were merged and pushed but never tagged
  or released. They are now tagged on their merge commits.

### Notes
- Haiku 5.5 is announced for "the coming weeks". Haiku is still not used.

## [2026-09-22] - PowerShell Deploy Fixes (v4.1.1)

### Fixed
- **`scripts/deploy_agents.ps1` crashed at the end of a non-interactive run.**
  The plugin prompt was gated on `[Environment]::UserInteractive`, which stays
  true under `powershell -NonInteractive`, so `Read-Host` threw and the run
  aborted before the Semgrep check and the completion summary. Agents and skills
  had already been deployed. A new `Test-Interactive` helper also treats
  `-NonInteractive` and redirected stdin as non-interactive.
- **The Semgrep check printed `Semgrep installed: vAt C:\...:175 char:19`.**
  Semgrep writes an update notice to stderr, and PowerShell wraps each stderr
  line in an `ErrorRecord`, which `Out-String` renders with a position block.
  The version parser took the first line containing a digit. `Invoke-Native`
  now keeps only the message text of stderr records, which also cleans up git's
  progress output, and the version is matched as `x.y.z`.

## [2026-09-22] - Claude Opus 5.5 Alignment (v4.1.0)

Claude Opus 5.5 (`claude-opus-5-5`) was released today. The `opus` alias now
resolves to it, so all 25 `opus` agents moved without a frontmatter sweep. It
costs $4/$20 per Mtok (Opus 5: $5/$25), cache reads are $0.20, it performs at
Fable 5.1 level on most work, and it generates output more than 30% faster. It
needs Claude Code v2.1.280+ and is now the `default` model on every plan.

### Changed
- **Effort guidance rebased on `medium`.** Opus 5.5 defaults to `medium`, one level
  below Opus 5, and Claude Code does not carry the Opus 5 setting over. Opus 5.5
  at `medium` matches or beats Opus 5 at `high`, so the roster still sets no
  `effort:` frontmatter. The "start at `xhigh` and sweep down" advice is replaced
  with "start at `medium`, reserve `xhigh`/`max` for measured gains", because Opus
  5.5 thinks more per turn than Opus 5 at the same level. The thinking-policy
  table moves down one notch to match.
- **Opus 5 steering is kept but marked re-test.** Delegation caps and the ban on
  self-verification prompts carry over as defaults, per Anthropic's guidance to
  re-evaluate Opus 5-specific instructions instead of dropping them.
- `sdk-compliance.md`: the Opus 5 feature section becomes an Opus 5.5 section. It
  covers four breaking changes (thinking can't be disabled, forced `tool_choice`
  returns 400, preserved thinking, and the computer-use toolset), progress updates
  arriving as `thinking` blocks, the new refusal categories (`bio`,
  `reasoning_extraction`), pricing and caching, fast mode at $8/$40, and a note
  that on Microsoft Foundry `opus` still resolves to Opus 4.6.
- `orchestration.md`: adds Opus 5.5 steering notes, a "don't mistake a report for
  completion" rule for `/loop`, and harness rows for 2.1.280.
- `standards.md`: Opus 5.5 migration notes and prompt-authoring rules for agent
  files (never ask an agent to print its reasoning, drop "think carefully" lines,
  name concrete anti-patterns).

### Added
- `chief-operations-orchestrator`: **time signals** for agent teams (an
  `elapsed Ns / Ms` budget) and an **unattended-run** rule (treat a text-only end
  of turn as a report, re-prompt with open items, cap at 2–3 continuations).
- `business-development-manager`, `client-success-manager`,
  `lead-generation-specialist`: an *Explore Before Acting* heuristic for work
  across connected apps (email, docs, CRM).
- `ux-ui-architect`, `frontend-developer`: a *Name the Defaults to Avoid*
  heuristic for design work with no design direction.
- `cyber-sentinel`: a *Safeguard-Aware* heuristic covering the Opus 5.5
  classifiers and the Cyber Verification Program.

### Notes
- Sonnet 5.5 and Haiku 5.5 are announced for "the coming weeks". The `sonnet`
  alias will follow automatically. With Opus 5.5 at ~1.33× Sonnet 5's price, the
  sonnet/opus split is due for an eval-based review when Sonnet 5.5 lands.

## [2026-08-18] - Plugin Renamed to `noe` (v4.0.2)

### Breaking — the plugin id is now `noe`

Every skill and agent is addressed by `<plugin>:<name>`, so the old id spent 16
characters before reaching the part that identifies anything:

```
before   nation-of-elites:pipeline-quality (pipeline-quality)
after    noe:pipeline-quality (pipeline-quality)

before   nation-of-elites:03_Engineering_Division:backend-developer
after    noe:03_Engineering_Division:backend-developer
```

On a phone, or in a narrow pane, the prefix was consuming the visible line and
truncating to `…n-of-elites:` — you could not read what you were typing. 13
characters come off every id in the plugin.

**Migration — a reinstall, not an update.** The id lives in the marketplace
manifest, so pulling the repo is not enough:

```
/plugin uninstall nation-of-elites
/plugin marketplace remove nation-of-elites
/plugin marketplace add advisely/claude-code-agents-team-nation-of-elites
/plugin install noe@noe
```

The GitHub repository name is unchanged — only the plugin id moved. An old
`"nation-of-elites@nation-of-elites": true` entry left in `settings.json` is
inert after uninstall and can be deleted.

### Fixed
- **`marketplace.json` had drifted to "35 skills" and nothing caught it.**
  `check-version-consistency.sh` read the description in `plugin.json` but not the
  duplicate in `marketplace.json`, so the stale count survived v4.0.0 and v4.0.1.
  The gate now checks both descriptions, and asserts the two manifests agree on
  the plugin name — the string that prefixes every id a user types.

## [2026-08-18] - Deploy Data-Safety Fix & Doc Reconciliation (v4.0.1)

### Fixed
- **`scripts/deploy_agents.ps1` could destroy a working tree it was pointed at.**
  `Test-GitRepo` treated every non-zero `git rev-parse` as "not a valid clone",
  including git's `fatal: detected dubious ownership` refusal — which is routine
  when Windows reaches a WSL path (`\\wsl.localhost\...`). The script concluded the
  directory was garbage and replaced it, rewriting 135 files to CRLF and stripping
  every executable bit before the clone itself failed.

  Two independent guards now prevent this:
  - `Get-GitRepoState` distinguishes **refused** (a permission complaint, with the
    `safe.directory` command to fix it) from **invalid** (no repository present).
    A refusal aborts; it never deletes.
  - A directory named by `-RepoDir` is never deleted or re-cloned. Only the managed
    cache under `$env:TEMP` is treated as disposable, because only that one is ours.
    A caller-supplied tree that is diverged or offline now deploys as it stands.

### Changed
- `SKILLS.md` and `docs/rules/skills-integration.md` claimed `qa-engineer` and
  `automated-test-scripter` preload `webapp-testing`, which neither declares, while
  omitting `pytest-patterns`, which both do. The maps now match the frontmatter, and
  `webapp-testing` is documented as a recommended companion rather than a preload.

## [2026-08-18] - Pipeline Consolidation: Five Skills to Three (v4.0.0)

### Breaking — deploy contract for `pipeline-full-build-cloud`

Production deploys must now pin the image to an explicit version the compose
file resolves, and Step 8 asserts this before deploying:

```yaml
services:
  app:
    image: ${APP_IMAGE}:${APP_VERSION}   # APP_VERSION lives in $REMOTE_APP_DIR/.env
```

**If your compose file uses a floating tag (`:latest`) or an inline literal
version, the deploy will now abort** with a message naming this requirement.

Why it changed: the previous rollback retagged `$APP_IMAGE:latest`, a tag nothing
in the chain ever created and the compose file need not reference. Rollback
therefore exited 0 having changed nothing — the release was marked superseded
while production kept serving the broken build. Pinning the version is what makes
the one-command rollback real rather than nominal. Migration is one line in your
compose file plus an `APP_VERSION=` entry in the remote `.env`.

### Removed (BREAKING)
- `pipeline-full-build` and `pipeline-review` are no longer invocable. Content redistributed:
  the release spine into both variant skills, the simplify and review passes into
  `pipeline-quality` steps 10–11.

### Changed
- `pipeline-quality` is now the complete pre-merge pipeline: 15 steps across deterministic
  gates (1–9), a reasoning fan-out (10–11) and consuming gates (12–14).
- `pipeline-full-build-cloud` is a standalone chain with **VPS + docker compose over SSH** as
  the primary deploy path; Kubernetes is a documented secondary branch.
- `pr-ready` and `feature-workflow` delegate to `/pipeline-quality` instead of inlining checks.

### Added
- Local Playwright E2E (quality step 7) and production critical-path E2E with temporary
  accounts (cloud step 9), with mandatory teardown and an orphan sweep.
- Zero-debt and no-regression gates; named deferrals must be recorded in `PLAN.md`.
- Worker purge and app-scoped cleanup — the VPS is multi-app, so host-wide prunes are forbidden.
- `scripts/check-version-consistency.sh`, wired into quality step 0.

### Fixed
- **Silent gate failure:** `code-reviewer` emitted Critical/Major/Minor while the gate blocked on
  Critical/High. Major findings — semantically High — passed a gate that should have stopped them.
  One four-level scale now applies everywhere.
- 11 phantom skill names in `CONTRIBUTING.md`; three dangling level-3 resource links in
  `security-audit`; `owasp-checklist` references; skill-count and version drift across five files.

## [2026-08-08] - Security Gate in the Release Pipelines (v3.18.0)

`/pipeline-quality` listed Semgrep as its only security step, and a Semgrep that never started was indistinguishable from a Semgrep that found nothing. The `security-guidance` plugin was installed alongside the pipelines but never referenced by them — and because it is hooks-only, "it is enabled" and "it ran" are different claims that nothing checked. A release shipped past both, and the cross-tenant read it missed was found later by a manual review.

### Added

- **Step 4 is now a three-part Security Gate** in `/pipeline-quality`, replacing the single Semgrep step. Step numbering is unchanged (1–8), so nothing that cross-references Step 4 breaks.
  - **4a — `security-guidance` readiness.** The plugin exposes no command; it is hooks-only (`SessionStart`, `UserPromptSubmit`, `PostToolUse`, `Stop`, and an agentic reviewer on `git commit`). You cannot run it, so the gate confirms it is *armed*: installed, enabled in settings, `hooks.json` present, and the agent SDK importable from `~/.claude/security/agent-sdk-venv`. That last condition is the one that matters — when the `SessionStart` venv build fails, the deepest layer stops running while the plugin still reports as enabled.
  - **4b — Semgrep SAST**, unchanged in behavior, now explicit that an unavailable CLI or MCP server is `NOT RUN`.
  - **4c — `/security-review`**, the agentic pass that traces data flow across files and reaches what pattern matching cannot: IDOR, authorization bypass, tenant-scope confusion, cross-file SSRF. Includes the range-selection note for when the branch is already merged and a bare `git diff` is empty.
- **`NOT RUN` as a first-class outcome.** Every security check reports PASS / FAIL / **NOT RUN**, and `NOT RUN` may never be recorded as a pass. This is the rule the whole change exists for: a scanner with no server, a hook that never fired, and a clean scan are three different results that look identical in a log which only records findings.
- **Deploy-time security precondition** in `/pipeline-full-build` Step 12 and `/pipeline-full-build-cloud` Step 12. Every Step 4 check is restated before shipping. A HIGH finding blocks; a `NOT RUN` ships only as a named decision, never as an unnoticed gap.
- **Security Gate Record** section in the `/pipeline-full-build` report, and a Security Gate row in its phase table.
- **Multi-tenant scope check** in `/pipeline-full-build-cloud` Step 1. On a fleet serving many tenants, the highest-impact bug is not injection but a request authorized against one tenant identifier and answered with another's data — which type-checks, lints, and passes every test exercising the honest path. The check asks one question of each route taking a tenant id in the path: which value proved authorization, and which value reaches the `WHERE` clause? Reconcile in shared middleware, because a check each handler must remember is a check that eventually is not run.

## [2026-07-26] - Multi-Home Deploy Targeting (v3.17.0)

Both deploy scripts resolved their target as `$HOME/.claude` (bash) and `$env:USERPROFILE\.claude` (PowerShell). That is wrong on any machine where Claude Code runs as a different account than the one invoking the script — most commonly under `sudo`, where `$HOME` is `/root`, or on a box where Claude is run as root while the project lives in a user's home. The failure is silent: the deploy reports success against an install nobody runs.

### Fixed

- **Deliberate target resolution.** Precedence is now `--claude-dir` / `-ClaudeDirOverride` (explicit), then `$CLAUDE_CONFIG_DIR` / `$env:CLAUDE_CONFIG_DIR` (Claude Code's own variable, which it does honour), then — in bash — `$SUDO_USER`'s home when running under sudo, then `$HOME`. The script now prints which installs it is writing to before it writes.
- **Sudo redirection.** Running under `sudo` targets the invoking user's home rather than `/root`, with a warning naming both paths so the choice is visible and overridable.
- **Ownership restoration.** A root-run deploy into a user's home now `chown`s the tree back to that user afterwards. Files written as root are unreadable to the account that actually runs Claude — which had to be repaired by hand.
- **Cache guard widened to every install.** `--repo-dir` is refused if it points inside *any* Claude install on the machine, not just the targeted one. Previously `--repo-dir /home/other/.claude/projects` passed validation while deploying elsewhere, and that path gets `rm -rf`'d on cache corruption.
- **PowerShell `$home` collision.** The cache guard looped over `foreach ($home in ...)`; `$home` is a read-only automatic variable, so the guard threw `VariableNotWritable` instead of validating. Renamed to `$claudeHome`.

### Added

- **`--list-homes` / `-ListHomes`** — enumerate every Claude install found and how long since each was *actually used*, marking the most recent. Run this first when unsure which install is live.
- **`--all-homes` / `-AllHomes`** — deploy to every install that has real Claude history, in one invocation.
- **Liveness probing** reads only artifacts a human using Claude produces — `history.jsonl`, `projects`, `sessions`, `shell-snapshots`, `todos`. `settings.json` is deliberately excluded: `plugin install` rewrites it, which would make a dormant install look active the moment you deploy to it.

### Changed

- Destination paths are recomputed per target rather than fixed at startup, which is what makes `--all-homes` possible. In PowerShell the per-target work moved into `Invoke-DeployToTarget` / `Invoke-ValidateTarget`; machine-wide steps (repo sync, plugin prompt, Semgrep check) still run once.

## [2026-07-26] - Desktop/Cloud Variant Split (v3.16.0)

`pipeline-full-build` carried both targets as inline branches under Steps 8–10 and 12. That framing understated the divergence: desktop and cloud differ in **compilation, tests, and validation** — not just packaging — so the branches were extracted into two sibling skills. Skill count is now **35**.

### Added — `pipeline-full-build-desktop`

The Electron (and Electron + Python hybrid) release path. What has no cloud equivalent:

- **Local compilation against the Electron ABI.** Native modules compile against Electron's V8 ABI, not the system Node's — the most common cause of "works in dev, crashes when packaged." Adds `electron-rebuild` plus a per-module load check *under the Electron runtime*, and PyInstaller freezing with a standalone-execution check for hybrid apps. Both failure modes are invisible in dev, where a system Node and system Python are on PATH.
- **Signing as a gate, not a step.** Windows `signtool verify`, macOS `codesign --deep --strict` + hardened-runtime check + `stapler validate` for the notarization ticket, Linux GPG detached signature, signed `SHA256SUMS`. An unsigned artifact is blocked by SmartScreen/Gatekeeper on the user's machine — by which point the release is already public.
- **Packaged-artifact validation (Step 10).** Everything prior validates *source*; this validates what a user downloads. Installer size sanity, asar hygiene (no `.env`/`.pem`/sourcemaps bundled), **launch smoke test of the built binary**, clean-profile first run, offline start, and a cross-platform matrix (universal-binary `lipo` check, deb dependency graph).
- **Distribution with feed verification.** Update-feed version *and* checksum must match the published artifact before announcing — a feed/artifact mismatch makes every client download then reject the update. Staged percentage rollout, because desktop has no server-side rollback: a bad build can only be superseded by the next one, and only for users who still receive updates.
- **Electron security gates added to Step 1.** Blocks `nodeIntegration: true`, `contextIsolation: false`, `webSecurity: false` — the top three Electron RCE vectors, none of which any packaging step catches.

### Added — `pipeline-full-build-cloud`

The containerized web/API path. What desktop never faces:

- **Supply chain provenance.** SBOM via syft, Trivy CVE gate on HIGH/CRITICAL with `--ignore-unfixed` (blocking on unpatchable CVEs stalls releases without improving security), cosign image signing, and a credential-in-layer scan of `docker history`.
- **Migration dry-run against a restored production schema**, not a synthetic one — drift between the two is exactly what breaks deploys. Runs up/down/up to prove reversibility, then inspects `pg_locks` for exclusive locks that would take the service down.
- **Staging validation.** Container smoke including **SIGTERM handling** (a container that ignores it drops in-flight requests on every rolling deploy, forever), Pact contract tests so existing clients keep working, and k6 load thresholds on p95 latency and error rate.
- **Canary → rolling deploy with a real rollback.** Expand-only migrations are the precondition that makes `kubectl rollout undo` actually safe; the canary holds at 10% for a telemetry cycle with an error-rate query before the fleet moves.
- **Infra gates added to Step 1.** `kubectl apply --dry-run=server` (catches admission failures the client-side check misses), hadolint, non-root `USER` check, secret-in-Dockerfile check, and `oasdiff` breaking-change detection against the base spec.

### Changed

- **`pipeline-full-build`** now owns the shared spine — Steps 0–7, 11, 13–16 — and routes Phase 3 and Step 12 to the variant skill on stack detection. The safety contract stays in one place; the divergent build/test/validate work lives with the target it belongs to. Run the parent for automatic routing, or a variant directly when the target is known.
- **`CLAUDE.md`, `README.md`, `SKILLS.md`, `docs/rules/orchestration.md`, plugin + marketplace manifests** — skill count 33 → 35, and the pipeline paragraph rewritten around the parent/variant split.
- **`.gitignore`** — ignores `.claude/` (local `settings.local.json` and `agent-memory/`), which had been showing as permanent untracked noise.

## [2026-07-26] - End-to-End Release Chain & Data-Safe Deploy Scripts (v3.15.0)

Two independent bodies of work: the **pipeline skills** grew from a pre-merge gate into a complete concept-to-production release chain, and the **deploy scripts** were rebuilt around manifest-scoped deletion after an audit found they could delete user-authored content.

### Added — Pipeline Release Chain

`pipeline-full-build` went from a linear 8-step build to **7 phases / 17 steps**: Safeguard → Verify → Integrate → Build → Ship → Document → Reclaim.

- **Phase 0 — Safeguard (new).** Verified `git bundle` failsafe backup, untracked local state, production DB dump, and the currently-deployed image saved as a rollback target. Enforces a **retention invariant**: at least one verified backup must exist at all times; if exactly one exists it is never pruned, regardless of age. A failed `git bundle verify` halts the pipeline.
- **Phase 2 — Integrate (new).** Version bump → commit → **merge to main** → **push to GitHub**. The merge step re-runs the quality gate *after* the rebase to catch semantic conflicts — two independently-correct changes that pass `git merge` and fail the build. The push step verifies the commit actually landed on `origin/main` rather than trusting a log line that scrolled past.
- **Phase 4 — Ship (expanded).** Release tagging now gated on the commit already being on `origin/main` and green in CI. **Deploy to production (new)** records the previous version as an explicit rollback target and requires a one-command reversal path. **Post-deploy verification (new)** checks health, asserts the live version matches what was shipped, runs production smoke tests over happy *and* critical non-happy paths, and rolls back on failure.
- **Phase 5 — Document (new).** Step 14 updates project docs (CHANGELOG, README, `docs/**`, API/OpenAPI, MIGRATION, PLAN). Step 15 updates **and optimizes** the Claude memory layer — deduplicate facts split across `CLAUDE.md` and rule files, demote detail out of always-loaded `CLAUDE.md` into on-demand rule files, prune retired guidance, sharpen `description:` fields (the routing signal), and verify every referenced path, agent, and skill still resolves.
- **Phase 6 — Reclaim (new).** Local build/cache junk, git housekeeping, **dangling Docker images**, VPS log rotation and release-directory pruning, and backup retention. Keeps the current release, the rollback target, and all volumes. Explicitly forbids `docker system prune -a --volumes`. Never runs after a failed deploy.

### Added — Test Case Coverage Matrix

- **`pipeline-quality` Step 6 (new).** Step 5 proves the tests that exist pass; Step 6 proves the tests that *should* exist are there. Requires **happy path, non-happy path, and edge case** coverage for every behavior changed in the diff, with a per-class blind-spot table (boundaries, empty/max inputs, null vs. undefined vs. absent, unicode, idempotency, timezone/DST, float precision, pagination edges). Includes an **assertion-quality check** that flags tests which run but assert nothing — coverage theater being worse than no test, because it reads as covered. Gate: any changed behavior lacking a non-happy-path or edge case test fails the step; "no edge cases apply" must be justified, not defaulted.
- The gate is now **8 steps** (was 7) and the report carries a per-behavior matrix table.

### Added — Commit Pass

- **`pipeline-review` Pass 3 (new).** Runs only when Pass 1 left tests green and Pass 2 returned zero 🔴/🟠 findings. Conventional Commits format, deliberate staging (never blind `git add -A`), a secret scan over the *staged* set, and a hard rule against committing to the default branch. A simplification-only pass commits as `refactor`, never `feat`.

### Fixed — Deploy Scripts: Data-Loss Vectors (both platforms)

An audit of `deploy_agents.sh` / `deploy_agents.ps1` found three ways an install or update could destroy user data. All three are fixed and verified end-to-end on WSL2 and Windows PowerShell 5.1.

- **Agent mirroring deleted user-authored agents.** `rsync -a --delete` and `robocopy /MIR` mirrored `agents/`, silently removing any agent the user wrote. Deletion is now **manifest-scoped**: the deploy records what it installs in `~/.claude/.noe-manifest-agents` / `.noe-manifest-skills` and only ever removes paths it installed itself. Unrecognized content is assumed to be the user's and left alone. `/MIR` became `/E`; `--delete` is gone.
- **`--force-wipe` / `-ForceWipe` destroyed the skills tree.** It ran `rm -rf ~/.claude/skills`, taking Anthropic's official skills *and* any user-authored skill with it; only the Anthropic set was re-fetched. It now removes just the manifest-listed skills this deploy owns.
- **The cache-path guard missed subdirectories.** `--repo-dir ~/.claude/projects` passed validation and would have been `rm -rf`'d, taking Claude Code session transcripts and memory. The guard now rejects anything under `~/.claude`, and reports the refusal — previously the warning was swallowed by a command substitution, so the script aborted with an exit code and no message.
- **Backups before every destructive step.** Timestamped copies land in `~/.claude/backups`; an unwritable backup path aborts rather than deleting unbacked data.
- **First-run adoption is conservative.** With no manifest present, the deploy adopts only files the repo currently ships — never the whole existing tree. A short explicit list handles agents retired before manifest tracking existed (currently `Tech_Lead_Orchestrator.md`), so stale-agent purging still works without putting user files at risk.
- **PowerShell BOM bug.** PS 5.1's `-Encoding UTF8` writes a byte-order mark, which rode along on the first manifest entry and stopped it from ever matching a real path. Manifests are now written BOM-less, with a defensive strip on read.

### Changed

- **`CLAUDE.md`** — pipeline skills paragraph rewritten around the 7-phase chain and its safety contract: nothing deleted before it is backed up, nothing ships before it is verified, nothing reclaimed before the release is confirmed healthy.
- **`SKILLS.md`** — all three pipeline skill entries expanded to the new step counts and phase structure.
- **`pipeline-quality` / `pipeline-review`** — each gained a *Position in the Release Chain* section, so the three skills document how they compose rather than only what they do individually.
- **`pipeline-review`** — now notes the official `code-simplifier` and `code-review` plugins as lighter single-purpose alternatives to Pass 1 and Pass 2.

## [2026-07-25] - Claude Opus 5 Alignment, Delegation Discipline & Claude Cowork Support (v3.14.0)

**Claude Opus 5** (`claude-opus-5`) shipped 2026-07-24 — near-frontier intelligence at Opus 4.8's price ($5/$25 per Mtok, 1M context, 128K output), now the default model on Claude Max. As with Sonnet 5, no frontmatter sweep was needed: all 25 `opus` agents inherited it via the alias-based policy.

The substantive work in this release is **not** the model-ID refresh. Opus 5 reverses two behaviors this repo had spent two releases documenting for Opus 4.8, so guidance that was correct in v3.13.0 is now actively counterproductive. Separately, **Claude Cowork** began loading plugins — which means the full agent roster now runs on a surface aimed at non-technical knowledge work.

### Changed — Two Behavioral Reversals (the load-bearing edits)

- **Subagent delegation inverted.** Opus 4.8 *under*-reached for subagents, so `orchestration.md`, `sdk-compliance.md`, and the Chief Operations Orchestrator all told the model to "spawn N subagents in parallel" explicitly. Opus 5 delegates freely and needs a **cap, not a nudge**. Replaced the fan-out prompting with a new **Delegation Discipline** section: delegate only independent sizeable tracks, prefer one subagent over several, never delegate verification, launch parallel agents in a single message.
- **Verification scaffolding removed as an anti-pattern.** Opus 5 verifies its own work unprompted; instructions to verify ("add a final verification step", "double-check before responding") now cause over-verification with no capability gain. This **inverts a standard prompting best practice**, so `standards.md` gained a *Prompt-Authoring Notes* section warning against it, and the orchestrator was told not to add verification stages on top of subagent output. The agent and skill bodies were audited — none carried such scaffolding, so no deletions were needed there.

### Added — Claude Opus 5

- **`docs/rules/sdk-compliance.md`** — "Claude Opus 5 Features (SDK-Level)" replaces the Opus 4.8 section. Documents both breaking changes (thinking on by default; `thinking: disabled` capped at `high` effort, validated per request), the new beta features (mid-conversation tool changes, automatic refusal fallbacks via `fallbacks="default"`), the 512-token prompt-cache minimum, Claude-API-only fast mode, the separate rate-limit bucket, and a nine-row behavior-shift table.
- **`CLAUDE.md`** — "Claude Opus 5 Alignment (v3.14.0)" section, leading with the two breaking changes and two behavioral reversals.
- **`docs/rules/orchestration.md`** — Adaptive Thinking and Steering Notes rewritten for Opus 5; the two reversed items flagged ⚠️ so a reader who knows the 4.8 guidance sees the contradiction.
- **`docs/rules/thinking-policies.md`** — effort mapping annotated: thinking-on-by-default, the `low`/`medium` strength that makes effort the primary cost lever, and the disabled-thinking effort cap.
- **`docs/rules/standards.md`** — Opus 5 migration notes replace the 4.8 set; `opus` alias resolution and `effort:` guidance refreshed.

### Added — Claude Cowork Support

- **`docs/rules/orchestration.md`** — new "Claude Cowork" section: component-support matrix by surface, install path (*Customize → Plugins → Add marketplace*), and the four Cowork-specific constraints (cloud egress for connectors, per-machine local install, enterprise admin controls, built-in `pdf`/`docx`/`pptx`/`xlsx`/`canvas-design` skills not to duplicate). Maps the BD, Content, PMO, and Strategy wings onto Cowork's audience.
- **`CLAUDE.md`** — "Surface Coverage — Claude Cowork" section with the same matrix.
- **`docs/rules/sdk-compliance.md`** — "Surface Coverage" table: agents and hooks run in Claude Code and Cowork only; skills, slash commands, and connectors also run in plain chat.
- **`docs/rules/skills-integration.md`** — cross-surface availability table explaining why skills are the right home for portable knowledge, plus the relaxed `SKILL.md` frontmatter parsing (kebab/snake/camelCase, malformed files load with empty metadata).

### Added — Claude Code Harness Changes (2.1.181 – 2.1.219)

- **`docs/rules/orchestration.md`** — new harness-changes table covering background-by-default subagents, nested subagents to depth 3 (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`), the 200-per-session and 20-concurrent subagent caps, `/subtask` and the repurposed `/fork`, `/code-review` as a background subagent, the `claude agents` view and `Notification` hook, the new sandbox settings, and the "default" → "Manual" permission-mode rename.
- **Dynamic Workflows** — documented the new **medium size guideline (<15 agents)** default and `workflowSizeGuideline` setting, framed as complementary to Opus 5's delegation eagerness rather than a limit to raise.

### Changed — Server Tools

- **`docs/rules/sdk-compliance.md`** — server-tool versions bumped to `web_search_20260209` / `web_fetch_20260209` (dynamic filtering, in-sandbox result filtering before results reach context), with the warning not to separately declare `code_execution` alongside them.

### Changed — Metadata

- **`.claude-plugin/plugin.json`** — version `3.13.0` → `3.14.0`; description updated for Opus 5 + Cowork; keywords gained `cowork`, `opus-5`, `agents`.
- **`.claude-plugin/marketplace.json`** — marketplace and plugin descriptions updated for Opus 5 and Cowork.
- **`README.md`** — Opus 5 badge, Opus 5 / Subagent Coordination / Dynamic Workflows capability rows rewritten, new Claude Cowork row, thinking-policy effort note, footer bumped to v3.14.0.
- **`agents/07_Orchestrators/Chief_Operations_Orchestrator.md`** — Agent Teams and adaptive-thinking bullets rewritten for Opus 5; new delegation-discipline responsibility.

### Notes

- **No agent frontmatter changed.** The alias-based model policy (`model: opus` / `model: sonnet`, never a pinned ID) means the roster tracked Opus 5 on release day. This is the second consecutive release where that design paid off.
- **Rate limits are a separate bucket.** Opus 5 does not draw from the combined Opus 4.x pool — moving heavy orchestration volume neither frees nor inherits headroom. Check tier limits before shifting.

---

## [2026-06-30] - Claude Sonnet 5 Alignment, Haiku Removal & `/loop` Integration (v3.13.0)

Two model-ecosystem shifts landed: **Claude Sonnet 5** (`claude-sonnet-5`, released 2026-06-30) — the most agentic Sonnet yet, with a 1M-token context window and near-Opus-4.8 quality at lower cost — and Claude Code's **`/loop`** session-level recurring scheduler. This release aligns the workforce with both, and codifies a standing policy that **Haiku is never used**. No frontmatter sweep was needed for Sonnet 5 because all agents use model aliases (`sonnet` → `claude-sonnet-5` automatically).

### Added — Claude Sonnet 5

- **`docs/rules/sdk-compliance.md`** — new "Claude Sonnet 5 Alignment" section (1M context, near-Opus quality, context awareness, adjustable effort, updated tokenizer, stronger safety defaults, pricing). Header and model-targets table updated; `sonnet` now resolves to `claude-sonnet-5`.
- **`CLAUDE.md`** — new "Claude Sonnet 5 Alignment (v3.13.0)" section.
- **`README.md`** — Sonnet 5 badge, "Claude Sonnet 5" capability row, footer line.
- **`docs/rules/standards.md`** — alias comment + field-priority table note that `sonnet` → `claude-sonnet-5`.

### Added — `/loop` Recurring Tasks

- **`docs/rules/orchestration.md`** — new "Recurring Tasks (`/loop`)" section: syntax/behavior, a `/loop` vs `/schedule` vs subagents vs Dynamic Workflows decision table, orchestrator guidance, and a map of the nine inherently-recurring agents.
- **`CLAUDE.md`** — "Recurring Tasks — `/loop` (v3.13.0)" subsection.
- **`README.md`** — "Recurring Tasks (`/loop`)" capability row.
- **9 agent files** — `aiops-specialist`, `sre-specialist`, `observability-engineer`, `devops-engineer`, `client-success-manager`, `business-development-manager`, `lead-generation-specialist`, `market-intelligence-analyst`, `social-media-strategist` each gained a `Recurring Work (/loop)` section with a concrete example loop.

### Changed — Haiku Removal

- **`docs/rules/sdk-compliance.md`**, **`docs/rules/standards.md`** — removed `haiku` from the usable-model tables; added explicit policy that Haiku is not used (use `sonnet` as the floor for lightweight work). No agent ever used `model: haiku`; this makes the prohibition explicit.

### Fixed

- **`agents/09_Construction_Industry_Division/Construction_AI_Orchestrator.md`** — replaced a stale hard-coded `claude-3-5-sonnet-20241022` in a code sample with `claude-sonnet-5`.

### Bumped

- **`.claude-plugin/plugin.json`**, **`README.md`** — to v3.13.0.

## [2026-06-13] - Refresh Official Plugin Integrations (v3.12.0)

The "Official Plugin Integrations" doc was frozen at v3.7.0 — it listed only the MCP connector plugins (GitHub, Slack, Atlassian, …). Since then the official `claude-plugins-official` marketplace has grown a whole class of first-party **dev-workflow, tooling, and LSP plugins**. This release documents them so the workforce's plugin story reflects the current ecosystem; no agent or skill behavior changes.

### Changed

- **`CLAUDE.md`** — "Official Plugin Integrations" split into **MCP connectors (v3.7.0)** and a new **first-party dev-workflow & tooling plugins (v3.12.0)** subsection: Code workflow (`feature-dev`, `code-review`, `code-simplifier`, `pr-review-toolkit`, `code-modernization`, `commit-commands`), Security & quality (`security-guidance`, `hookify`), Authoring & extensibility (`skill-creator`, `plugin-dev`, `agent-sdk-dev`, `mcp-server-dev`, `claude-md-management`, `frontend-design`, `playground`, `session-report`, `claude-code-setup`), Language servers (TypeScript, Pyright, gopls, rust-analyzer, clangd, jdtls, kotlin, swift, php, ruby, lua, C#), and Output styles (`learning-output-style`, `explanatory-output-style`). Notes the intentional overlap with the marketplace's own skills (curated, division-aware) vs. the official plugins (drop-in single-purpose).
- **`.claude-plugin/plugin.json`**, **`README.md`** — bumped to v3.12.0.

## [2026-06-12] - pipeline-review Skill + Workflow Delegation (v3.11.0)

Closes a logic gap in the skills marketplace. Review and simplification existed only as **inline checklists** duplicated inside `feature-workflow` (Phases 5–6) and `pr-ready` (Step 5) — they never delegated to the existing `code-reviewer` agent or any shared skill, so the review logic was duplicated and free to drift. There was also no reasoning-based counterpart to `pipeline-quality` (which only runs deterministic CI gates). This release adds a single `pipeline-review` skill and makes both workflows delegate to it, so review/simplify logic lives in one place.

### Added

- **`skills/pipeline-review/SKILL.md`** - New reasoning-based review pipeline; the judgment counterpart to `pipeline-quality` (deterministic gates) and a sibling of `pipeline-full-build` (release automation). Two passes: **Pass 1 — Simplification** (behavior-preserving: reuse, simplification, efficiency, altitude, naming; tests must still pass) and **Pass 2 — Review** (severity-rated 🔴/🟠/🟡/🟢 across correctness, security, error handling, performance, maintainability, test adequacy). The review pass delegates to the `code-reviewer` agent; any 🔴 Critical / 🟠 High finding blocks merge. Stack-adaptive scope detection (branch diff by default) and a standardized report format.

### Changed

- **`skills/feature-workflow/SKILL.md`** - Phases 5 (Simplification) and 6 (Code Review) replaced with a single **Phase 5–6** that delegates to `/pipeline-review` instead of inlining the checklist.
- **`skills/pr-ready/SKILL.md`** - Step 5 ("Code Simplification Pass") now delegates to `/pipeline-review` for both the simplification and the severity-rated review; output report row updated accordingly.
- **`agents/03_Engineering_Division/Code_Excellence_Guild/Code_Reviewer.md`** - `skills:` frontmatter adds `pipeline-review` (now `[semgrep-sast, pipeline-quality, pipeline-review]`).
- **`CLAUDE.md`** - Skills section documents the three-way split (deterministic gate / reasoning review / release automation) and the workflow delegation; custom skill count 32 → 33.
- **`SKILLS.md`** - Added the `pipeline-review` catalog entry and updated the `code-reviewer` agent-skill map.
- **`.claude-plugin/plugin.json`** - Bumped to v3.11.0.
- **`README.md`** - Version badge and footer bumped to v3.11.0; skill count 32 → 33.

## [2026-06-07] - Data-Safe Deploy Scripts (v3.10.2)

Removes a data-loss footgun from the deploy scripts. The old "sanitize" step ran `rm -rf ~/.claude/projects`, which deletes Claude Code's file-system memory and every session transcript on each deploy (and `--force-wipe` deleted the entire `~/.claude`, including credentials and settings). The scripts now never touch user data.

### Fixed

- **`scripts/deploy_agents.sh`**, **`scripts/deploy_agents.ps1`** - `sanitize` no longer removes `~/.claude/projects`. The default deploy is now non-destructive: agents are mirrored in place (`rsync --delete` on bash; `robocopy /MIR` on PowerShell — which also fixes a folder-nesting bug from `Copy-Item` into an existing directory), and `projects/` (memory + transcripts), `settings.json`, and credentials are never read or written. `--force-wipe` / `-ForceWipe` now means "force-refresh deployed content" — it removes only `agents/` and `skills/`, not the whole `~/.claude`. Verified via an extracted-function test: in both default and force-wipe modes, `projects/`, credentials, and settings are preserved.

### Changed

- **`.claude-plugin/plugin.json`** - Bumped to v3.10.2.
- **`README.md`** - Version badge and footer bumped to v3.10.2.

## [2026-06-07] - Marketplace Installability Fix (v3.10.1)

Restores the plugin marketplace catalog that makes Nation of Elites installable via `/plugin`, and corrects install instructions that referenced a reserved marketplace name and non-existent plugin ids. Verified against the current Claude Code plugin spec (v2.1.168): all 74 agents load as recursively-discovered scoped subagents (e.g. `nation-of-elites:03_Engineering_Division:backend-developer`) and all 32 skills validate.

### Added

- **`.claude-plugin/marketplace.json`** - Marketplace catalog (name `nation-of-elites`) with a single self-referential plugin entry (`source: "./"`). This is the missing piece that lets users run `/plugin marketplace add advisely/claude-code-agents-team-nation-of-elites` then `/plugin install nation-of-elites@nation-of-elites`. `plugin.json` alone never made the repo installable — it describes a plugin; the marketplace file is the catalog that points to it. (An earlier changelog claimed `marketplace.json` was "no longer needed with proper `plugin.json`" — that was incorrect; the two files serve different purposes.) `version` is intentionally omitted from the marketplace entry so `plugin.json` remains the single source of truth.

### Fixed

- **`README.md`** - "Plugin Installation" rewritten to the correct two-step marketplace flow (`marketplace add` → `install nation-of-elites@nation-of-elites`). Removed the broken `/plugin install nation-of-elites@claude-plugins-official` line (that marketplace is reserved for official Anthropic plugins) and the non-functional `git clone … ~/.claude/plugins/nation-of-elites` line (not a supported load mechanism); added `claude --plugin-dir` for local development.
- **`scripts/deploy_agents.sh`**, **`scripts/deploy_agents.ps1`** - Official-plugin menu corrected: `jira` and `confluence` are not plugin ids — both ship in the single **`atlassian`** plugin. Added `gitlab`. The `@claude-plugins-official` references were already correct (that marketplace is auto-available) and were kept.
- **`docs/rules/orchestration.md`**, **`CLAUDE.md`** - Agent-plugin mapping and integration list updated to reflect the `atlassian` plugin (Jira + Confluence) and `gitlab`; noted that `claude-plugins-official` needs no `marketplace add`.

### Changed

- **`.claude-plugin/plugin.json`** - Bumped to v3.10.1.
- **`README.md`** - Version badge and footer bumped to v3.10.1.

## [2026-05-28] - Claude Opus 4.8 Alignment (v3.10.0)

Aligns the Nation of Elites with Claude Opus 4.8 (`claude-opus-4-8`, released 2026-05-28). The `opus` model alias now resolves to Opus 4.8 automatically via the Claude Code harness — no per-agent frontmatter sweep was required because all 74 agents use model aliases rather than hard-coded IDs. Opus 4.8 builds on 4.7 with **no breaking API changes**; the main behavioral shift to absorb is the new effort default.

### Added

- **`docs/rules/sdk-compliance.md`** - New Opus 4.8 feature subsections: Dynamic Workflows (research preview), mid-conversation system messages, refusal `stop_details`, fast mode (`speed: "fast"`), and the lower 1,024-token prompt-cache minimum. Steering notes updated for sharper judgment/honesty (~4× fewer unremarked code flaws), better tool triggering, and better long-context/compaction recovery.
- **`docs/rules/orchestration.md`** - New "Dynamic Workflows (Opus 4.8, Research Preview)" section (plan a task → hundreds of parallel verified subagents in one session) and a "sharper self-checking" steering note.
- **`README.md`** - New SDK feature rows for Dynamic Workflows and mid-conversation system messages.
- **`CLAUDE.md`** - "Claude Opus 4.8 Alignment" section expanded with judgment/honesty, tool-triggering, long-horizon coding, and dynamic-workflow shifts.

### Changed

- **Effort default is now `high`** (was `xhigh` in Claude Code on 4.7) — applied across `docs/rules/sdk-compliance.md`, `orchestration.md`, `thinking-policies.md`, `standards.md`, `README.md`, and `Chief_Operations_Orchestrator.md`. `xhigh` remains available for hard design/architecture/large-codebase work but is no longer the default.
- **Model alias resolution** updated to `claude-opus-4-8` everywhere it was documented as `claude-opus-4-7` (`sdk-compliance.md`, `standards.md`, `CLAUDE.md`).
- **Section headings & labels** moved from "Opus 4.7" to "Opus 4.8" across `docs/rules/` and `Chief_Operations_Orchestrator.md`.
- **`docs/rules/standards.md`** - Migration notes refreshed for 4.8: new effort default plus the new features; example frontmatter now uses `effort: high` with `high (default)` annotation.
- **`docs/rules/orchestration.md`** - "Fewer tool calls by default" steering note replaced with "Better tool triggering" (4.8 is less likely to skip a required tool call).
- **`.claude-plugin/plugin.json`** - Bumped to v3.10.0; description mentions Opus 4.8 alignment, high default effort, and dynamic workflows.
- **`README.md`** - Opus 4.8 badge + link, version badge v3.10.0, and footer updated with Claude Opus 4.8 / Dynamic Workflows.
- **`SKILLS.md`** - Header bumped to v3.10.

### Notes on Behavioral Shifts

All agents inherit these Opus 4.8 behaviors with no frontmatter changes:

- **Effort defaults to `high`** on all surfaces (API + Claude Code) — agents tuned for `xhigh` on 4.7 keep that via explicit `effort:` frontmatter; everything else now runs at `high` by default
- **Sharper judgment & honesty** — ~4× less likely to let flaws in its own code pass unremarked; flags uncertainty instead of over-claiming; works independently longer
- **Better tool triggering** — less likely to skip a required tool call than 4.7
- **Stronger long-horizon coding** — better long-context handling, fewer compactions, better compaction recovery
- **Adaptive thinking decides per turn** — fewer wasted thinking tokens at the same effort level

## [2026-04-19] - Claude Opus 4.7 Alignment (v3.9.0)

Aligns the Nation of Elites with Claude Opus 4.7 (`claude-opus-4-7`, released 2026-04-16). The `opus` model alias now resolves to Opus 4.7 automatically via the Claude Code harness — no per-agent frontmatter sweep was required because all 74 agents use model aliases rather than hard-coded IDs.

### Added

- **`docs/rules/sdk-compliance.md`** - Full Opus 4.7 feature section: adaptive thinking, `xhigh` effort level (new default in Claude Code), task budgets (beta), file-system memory improvements, high-resolution vision (2576px / 3.75MP, 1:1 pixel mapping), behavior-shift steering notes, SDK migration breaking-changes table.
- **`docs/rules/orchestration.md`** - Opus 4.7 steering notes (fewer subagents by default, fewer tool calls by default, more literal instruction following). Task Budgets section for long-running agentic loops.
- **`docs/rules/thinking-policies.md`** - Mapping table between existing scratchpad token budgets and Opus 4.7 effort levels (`low`/`medium`/`high`/`xhigh`/`max`).
- **`docs/rules/standards.md`** - SDK migration notes for Messages API callers (removed `thinking.budget_tokens`, removed sampling parameters, new tokenizer, omitted thinking content by default).
- **`CLAUDE.md`** - "Claude Opus 4.7 Alignment" section summarizing behavior shifts inherited by all agents.
- **`README.md`** - Opus 4.7 badge, Opus 4.7 feature row in Claude Agent SDK Features table, Task Budgets row, effort-level column in Thinking Policies table.

### Changed

- **Chief Operations Orchestrator** - Updated responsibilities to reference Opus 4.7 effort levels (`low` / `medium` / `high` / `xhigh` / `max`) instead of 4.6's four-level scale. Added task budgets (beta) as a coordination lever. Removed "Opus 4.6" label from Agent Teams section.
- **`docs/rules/sdk-compliance.md`** - Agent/division counts corrected to 74 / 12 (previously stale at 64 / 10).
- **`docs/rules/standards.md`** - Example frontmatter now uses `effort: xhigh` (Claude Code default on 4.7); model alias comment clarifies that `opus` resolves to `claude-opus-4-7`.
- **`.claude-plugin/plugin.json`** - Bumped to v3.9.0; description mentions Opus 4.7 alignment.
- **`README.md` footer** - Bumped to v3.9.0 and added Claude Opus 4.7 / Task Budgets / Adaptive Thinking callouts.

### Removed

- All "Opus 4.6" version labels across `docs/rules/`, `CLAUDE.md`, `CHANGELOG.md` header references, and `Chief_Operations_Orchestrator.md`. Repository is version-label-neutral for the current generation.

### Notes on Behavioral Shifts

All agents inherit these Opus 4.7 behaviors with no frontmatter changes:

- **Fewer subagents spawned by default** — orchestration prompts now say "spawn N subagents to do X, Y, Z in parallel" explicitly when fan-out is desired
- **Fewer tool calls by default** — raise effort or prompt explicitly for more tool use
- **More literal instruction following** — vague agent descriptions hurt more than they did on 4.6
- **Response length calibrates to task complexity** — "be concise" scaffolding is often redundant
- **More direct, less validation-forward tone** — partially overlaps with `humanizer` skill patterns
- **Improved file-system memory** — `memory: project` agents benefit without changes
- **Real-time cybersecurity safeguards** — `cyber-sentinel` should reference the Cyber Verification Program for authorized pentest work

### Stats

- **Total Agents**: 74 (unchanged)
- **Total Skills**: 32 (unchanged)
- **Files Changed**: 8 (3 rule files + CLAUDE.md + README.md + CHANGELOG.md + plugin.json + Chief_Operations_Orchestrator.md)
- **Breaking Changes**: None for harness users. SDK users calling the Messages API directly must migrate (see `docs/rules/sdk-compliance.md`).

---

## [2026-04-03] - Humanizer Skill Integration (v3.8.1)

### Added

- **`humanizer`** skill (32nd custom skill) - Remove signs of AI-generated writing from text
  - Based on Wikipedia's "Signs of AI writing" guide maintained by WikiProject AI Cleanup
  - Detects 29 distinct patterns across 5 categories (content, language, style, communication, filler/hedging)
  - Voice calibration: match a user's personal writing style from samples
  - Multi-pass auditing: draft rewrite → AI-ism detection audit → final revision
  - Source: [blader/humanizer](https://github.com/blader/humanizer) (MIT license)

- **Humanizer preloaded on 9 agents** across 2 full divisions:
  - Content & Localization Wing (4): `book-author`, `book-editor`, `publishing-specialist`, `translation-localization-specialist`
  - Business Development Wing (5): `proposal-architect`, `social-media-strategist`, `lead-generation-specialist`, `client-success-manager`, `business-development-manager`

### Changed

- **skills-integration.md** - Added Content & Localization Wing and Business Development Wing agent-skill mappings
- **SKILLS.md** - Added humanizer skill documentation, updated agent-skill mapping, updated roadmap and counts
- **CLAUDE.md** - Added humanizer skill description and agent mappings
- **README.md** - Updated skills badge (31→32), version badge (3.8.0→3.8.1), Content/BD agent tables with skills column, skills library section
- **plugin.json** - Bumped to v3.8.1, updated description with 74 agents and humanizer

### Stats

- **Total Agents**: 74 (unchanged)
- **Total Skills**: 31 → 32 (+1 skill)
- **Agents with humanizer preloaded**: 0 → 9
- **Files Changed**: 14 (1 new skill + 9 agents + 4 docs)

---

## [2026-03-30] - Content Wing, BD Wing, Orchestrator Rename & Opus Upgrades (v3.8.0)

### Added

- **Content & Localization Wing** (Division 10) - 4 new agents:
  - `book-author` - Draft and structure books, chapters, outlines with narrative voice
  - `book-editor` - Review and refine manuscripts for clarity, consistency, grammar, pacing
  - `publishing-specialist` - Book formatting, platform requirements (KDP, IngramSpark), metadata, ISBNs
  - `translation-localization-specialist` - Translate documents across languages with cultural fidelity

- **Business Development Wing** (Division 11) - 6 new agents:
  - `business-development-manager` - BD pipeline, opportunity tracking, deal lifecycle, win/loss analysis
  - `lead-generation-specialist` - Prospecting, outreach sequences, lead scoring, nurture workflows
  - `proposal-architect` - RFP responses, proposal workflow, compliance matrices, win themes
  - `client-success-manager` - Client lifecycle, onboarding, retention, renewals
  - `market-intelligence-analyst` - Competitive intelligence, market analysis, pricing strategy
  - `social-media-strategist` - Multi-platform social content, paid ads, campaigns

### Changed

- **Orchestrator renamed**: `tech-lead-orchestrator` → `chief-operations-orchestrator` (canonical)
- **Model upgrades to opus**: All BD Wing agents (6), Content Wing agents (3: book-author, book-editor, translation-localization-specialist), plus key Strategy Wing agents (business-analyst, functional-analyst, product-manager)
- **README.md completely refreshed**: New banner image (banner_v2.jpeg), updated badges (74 agents, 12 divisions), complete agent roster tables with Simple Icons for all 12 divisions
- **Organization rule file**: Updated with Divisions 10 and 11, full roster

### Stats

- **Total Agents**: 64 → 74 (+10 agents)
- **Total Divisions**: 10 → 12 (+2 divisions)
- **New Divisions**: Content & Localization Wing, Business Development Wing
- **Agents upgraded to opus**: 9+

---

## [2026-03-27] - Official Plugin Integrations, Agent Teams & README Overhaul (v3.7.0)

### Added

- **Official plugin autoconfiguration** in deploy scripts (bash + PowerShell)
  - Interactive setup for 12 official Anthropic plugins: GitHub, Slack, Jira, Linear, Figma, Sentry, Vercel, Firebase, Supabase, Notion, Confluence, Asana
  - Agent-to-plugin mapping documented in orchestration rules
  - Non-interactive fallback with manual install instructions

- **Agent Teams documentation** (experimental feature)
  - Enable via `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`
  - Detailed comparison table (Agent Teams vs Subagents)
  - Hook events: `TeammateIdle`, `TaskCreated`, `TaskCompleted`
  - Known limitations documented (session resume, nested teams, lead transfer)
  - Best practices: 3-5 teammates, 5-6 tasks each

- **New subagent features** documented in orchestration rules and standards:
  - `maxTurns` frontmatter field for cost control
  - `isolation: worktree` for git worktree isolation
  - MCP Elicitation support (servers request user input mid-workflow)
  - Hook `if` field (v2.1.85+) for permission-rule syntax filtering
  - LSP servers in plugins via `.lsp.json`
  - `effort` field for per-agent reasoning depth override
  - `mcpServers` field for scoped MCP server definitions

### Changed

- **README.md completely rewritten** with modern GitHub styling:
  - Shield badges (agents, divisions, skills, SDK compliance, version, license)
  - Complete agent roster table organized by department with Simple Icons
  - Collapsible sections for each division with icons
  - Official plugin integrations table
  - Streamlined quick start, documentation, and contributing sections

- **orchestration.md** expanded with:
  - Agent Teams experimental flag and configuration
  - Official plugin integrations table (12 plugins with agent mappings)
  - Subagent advanced features (maxTurns, worktree, elicitation, LSP, hooks)

- **standards.md** updated to Mar 2026 spec:
  - Added `effort`, `mcpServers`, and `if` hook fields to template
  - New field priority guidelines for maxTurns, isolation, mcpServers, effort

- **CLAUDE.md** updated with v3.7.0 features:
  - Official Plugin Integrations section
  - Agent Teams (experimental) section
  - New Subagent Features section

- **plugin.json** bumped to 3.7.0 with updated description and keywords

- **Deploy scripts** (bash + PowerShell) now include plugin autoconfiguration step

### Stats

- **Total Agents**: 64 (unchanged)
- **Total Skills**: 31 (unchanged)
- **Official Plugins Supported**: 0 -> 12
- **New Frontmatter Fields Documented**: 5 (maxTurns, effort, mcpServers, isolation details, hook if)
- **Files Changed**: 8 (README.md, CLAUDE.md, CHANGELOG.md, plugin.json, orchestration.md, standards.md, deploy_agents.sh, deploy_agents.ps1)

---

## [2026-03-14] - Semgrep SAST & Universal Pipelines (v3.6.0)

### Added

- **`semgrep-sast`** skill - Semgrep SAST scanning via CLI and MCP plugin integration
  - Default, OWASP, and secrets rule packs
  - Custom rule writing with pattern operators
  - Supply chain / dependency vulnerability scanning
  - CI/CD integration templates (GitHub Actions)
  - Severity mapping to NoE quality gates

- **`pipeline-quality`** skill - Universal quality gate pipeline
  - Auto-detects project stack (Python, Node, Rust, Go, Ruby, PHP, Java)
  - 6-step gate: lint, type check, Semgrep SAST, tests, supply chain, dependency audit
  - Desktop (Electron+Python) and cloud (web/API) variants

- **`pipeline-full-build`** skill - Universal full build pipeline
  - 8-step pipeline: version bump, quality gate, build, compile, package, CI, release, post-release
  - Desktop variant (Electron packaging) and cloud variant (Docker/K8s)

### Changed

- **Agent updates** - Added Semgrep and pipeline skills to 5 agents:
  - `cyber-sentinel`: +semgrep-sast
  - `code-reviewer`: +semgrep-sast, +pipeline-quality (plus Semgrep in automated pass workflow)
  - `qa-engineer`: +semgrep-sast, +pipeline-quality
  - `automated-test-scripter`: +semgrep-sast
  - `devops-engineer`: +semgrep-sast, +pipeline-quality, +pipeline-full-build

- **Deployment scripts** - Both bash and PowerShell now:
  - Check for Semgrep CLI installation and token configuration
  - Validate semgrep-sast and pipeline skills deployment
  - Report Semgrep status in deployment output

- **`pr-ready`** skill updated with Semgrep SAST scan step in security checks
- **`security-audit`** skill updated with Semgrep reference in static analysis tools

### Stats

- **Total Agents**: 64 (unchanged)
- **Total Skills**: 28 -> 31 (+3 skills)
- **Agents updated**: 5

---

## [2026-03-13] - Revit BIM Expert & Standards Alignment (v3.5.1)

### Added

- **`revit-bim-expert`** agent (64th agent) - Revit API specialist: pyRevit IronPython/C# scripting, Dynamo visual programming, Autodesk Platform Services (APS/Forge) cloud workflows, MCP connectors for Claude-to-Revit integration
- Updated Chief Operations Orchestrator delegation table with Revit BIM routing

### Fixed

- **Standards alignment**: Corrected agent counts across all documentation
  - Framework Specialists: 16 -> 19
  - Engineering Division: 25 -> 31
  - Total agents: 63 -> 64
- **Missing `permissionMode: acceptEdits`** on `autodesk-cloud-construction-expert` and `construction-ai-orchestrator`

### Changed

- **CLAUDE.md optimized**: Reduced from 329 -> 56 lines (85% token reduction) while preserving all essential information
- **Organization rule file**: Updated agent counts and added Revit BIM Expert to roster

### Stats

- **Total Agents**: 63 -> 64 (+1 agent)
- **Engineering Division**: 25 -> 31 agents (corrected count)
- **Framework Specialists**: 16 -> 19 (corrected count)
- **Files changed**: 14 (1 new agent + 13 modified)

---

## [2026-03-01] - Silent Failure Audit Skill (v3.5.0)

### Added

- **`silent-failure-audit`** skill - Cross-project truthfulness verification for status/health/detection code
  - Automatically loaded by `code-reviewer`, `cyber-sentinel`, `qa-engineer`, and `automated-test-scripter`
  - Detects code that passes tests but lies about reality (phantom detections, mock-only validation, silent swallowing)
  - No per-project CLAUDE.md changes required - the skill travels with the agents

### Stats

- **Total Agents**: 63 (unchanged)
- **Total Skills**: 27 -> 28 (+1 skill)

---

## [2026-02-22] - Official Spec Compliance, Persistent Memory & Skills Preloading (v3.4.0)

### Major Update - Feb 2026 Official Spec Alignment

Full audit against official Anthropic documentation (Feb 2026), 6+ popular community repos (wshobson/agents, VoltAgent, affaan-m, 0xfurai), and Claude Code CLI v2.1.50 spec. Updated 28 agent files and 2 documentation files.

### Added - Persistent Agent Memory (7 agents)

- **`chief-operations-orchestrator`**: `memory: project` - Remembers decisions, team assignments, project context
- **`code-reviewer`**: `memory: project` - Remembers code patterns, style conventions, recurring issues
- **`cyber-sentinel`**: `memory: project` - Remembers vulnerabilities found, security patterns, scan history
- **`functional-analyst`**: `memory: project` - Remembers FSD, acceptance criteria, domain glossary
- **`code-archaeologist`**: `memory: project` - Remembers codebase structure and previous findings
- **`integration-specialist`**: `memory: project` - Remembers integration configs and MCP server patterns
- **`catia-design-expert`**: `memory: project` - Remembers design patterns and MCP connector configs

### Added - Skills Preloading (18 agents)

Framework specialists now preload matching skills at startup via `skills:` frontmatter:

- `django-expert` -> `django-patterns`
- `react-expert` -> `react-patterns`
- `vue-expert` -> `vue-patterns`
- `nextjs-expert` -> `nextjs-patterns`
- `rails-expert` -> `rails-patterns`
- `java-expert` -> `java-patterns`
- `go-expert` -> `go-patterns`
- `laravel-expert` -> `laravel-patterns`
- `react-typescript-expert` -> `react-patterns, typescript-patterns`
- `tailwind-css-expert` -> `tailwind-patterns`
- `antd-ui-developer` -> `antd-patterns`
- `crypto-api-developer` -> `crypto-defi-patterns`
- `financial-systems-expert` -> `financial-trading-patterns`
- `cyber-sentinel` -> `security-audit`
- `devops-engineer` -> `github-actions, kubernetes-deployment`
- `cloud-architect` -> `terraform-patterns`
- `qa-engineer` -> `pytest-patterns`
- `automated-test-scripter` -> `pytest-patterns`

### Added - Permission Modes (16 agents)

All code-writing framework specialists now use `permissionMode: acceptEdits` for frictionless development flow.

### Added - CATIA MCP Connector Support

Enhanced `catia-design-expert` with 90+ lines covering:
- **CATIA v5 connector**: COM/VBA automation via Python (pywin32) or Node.js MCP server
- **CATIA v6 connector**: 3DEXPERIENCE REST API via HTTP-based MCP server
- **MCP tool definitions**: `catia_open_part`, `catia_add_feature`, `catia_run_ekl`, `catia_export`, etc.
- **MCP resource definitions**: `catia://parameters`, `catia://feature-tree`, etc.
- **Development workflow**: 8-step process from assessment to documentation
- **Delegation to `integration-specialist`** for MCP scaffolding and OAuth

### Changed - Model Optimization

- **`integration-specialist`**: `model: opus` -> `model: sonnet` (integration work doesn't need opus-level reasoning)

### Changed - Description Improvements

- **`cyber-sentinel`**: Added "Use PROACTIVELY for security audits" trigger and memory note
- **`integration-specialist`**: Added "Use when connecting to external APIs" trigger and memory note

### Changed - Documentation Updates

- **`docs/rules/standards.md`**: Updated agent format template with full Feb 2026 official spec (memory, skills, permissionMode, hooks, isolation, background, maxTurns)
- **`docs/rules/agent-selection.md`**: Added "New Features (Feb 2026)" section documenting persistent memory, skills preloading, and permission modes
- **`CLAUDE.md`**: Added v3.4 features summary table
- **`plugin.json`**: Version bumped to 3.4.0, updated description

### Stats

- **Total Agents**: 63 (unchanged)
- **Agents with `memory: project`**: 0 -> 7
- **Agents with `skills:` preloading**: 0 -> 18
- **Agents with `permissionMode:`**: 0 -> 16
- **Files changed**: 30 (28 agents + 2 docs)
- **Lines added**: 475+
- **Model cost optimization**: 1 agent demoted from opus to sonnet

---

## [2026-02-14] - Anthropic Best Practices Alignment & New Agents (v3.3.0)

### 🏗️ Major Update - Modular Rules Architecture & Opus 4.6 Alignment

This release restructures CLAUDE.md into modular rule files per Anthropic's latest best practices, adds two new specialist agents, and integrates Opus 4.6 features including Agent Teams and adaptive thinking.

### Added - Modular Rule Files (7 files)

- **`docs/rules/organization.md`** (46 lines) - Division structure and full agent roster
- **`docs/rules/orchestration.md`** (73 lines) - Agent Teams, subagent coordination, context compaction, adaptive thinking
- **`docs/rules/thinking-policies.md`** (40 lines) - Reasoning budgets (100-800 tokens) per role
- **`docs/rules/sdk-compliance.md`** (66 lines) - Claude Agent SDK alignment, Opus 4.6 features, server-side tools
- **`docs/rules/agent-selection.md`** (70 lines) - Division selection guide and invocation patterns
- **`docs/rules/skills-integration.md`** (46 lines) - Skills vs agents, progressive disclosure, agent-skill mapping
- **`docs/rules/standards.md`** (58 lines) - Agent format standards, documentation standards, strict tool use

### Added - New Agents (2)

- **`rust-expert`** - Rust programming specialist: ownership/borrowing, zero-cost abstractions, async/await, unsafe boundary documentation, clippy/audit workflows
- **`unreal-engine-expert`** - Unreal Engine 5 specialist: C++ gameplay programming, Blueprints, Nanite/Lumen rendering, GAS multiplayer, World Partition, cross-platform deployment

### Added - Opus 4.6 Features

- **Agent Teams**: Parallel multi-agent coordination beyond simple subagent spawning (documented in orchestrator and orchestration rules)
- **Adaptive Thinking**: Effort levels (low/medium/high/maximum) for dynamic reasoning depth
- **Strict Tool Use**: `strict: true` schema validation for guaranteed tool input conformance
- **Server-Side Tools**: `web_search_20250305` and `web_fetch_20250305` documentation
- **MCP Connector**: Direct remote MCP server connections without client implementation
- **Context Compaction API**: Server-side beta feature noted alongside manual compaction

### Changed - CLAUDE.md Refactored

- **Reduced from 738 → 206 lines** — now a lightweight index pointing to 7 modular rule files
- **Structured memory pattern** — Identity & Voice (CLAUDE.md) → Facts & Canon (rule files) → Working Notes (PLAN.md, CHANGELOG.md)
- **UE5 quick start example** added to invocation patterns

### Changed - Chief Operations Orchestrator Enhanced

- Agent Teams section with comparison table (Agent Teams vs Subagents)
- Adaptive thinking capability with effort levels
- Routing rules for `rust-expert` and `unreal-engine-expert`
- Delegation table entries for both new agents

### Fixed - Documentation Accuracy

- **Agent count**: SKILLS.md corrected from 45 → 63
- **Roadmap**: v3.1 and v3.2 marked as released, v4.0 added as next milestone
- **Engineering Division count**: Updated across all docs to reflect new agents

### Stats 📈

- **Total Agents**: 61 → 63 (+2 agents)
- **Total Rule Files**: 0 → 7 (new modular architecture)
- **CLAUDE.md Size**: 738 → 206 lines (72% reduction)
- **Opus 4.6 Features**: 6 new capabilities documented
- **Engineering Division**: 23 → 25 agents
- **Framework Specialists**: 14 → 16 agents

---

## [2026-01-24] - Claude Code v2.1.x Alignment (v3.2.0)

### 🔧 Major Update - Full Claude Code v2.1.x Compliance

This release ensures complete compatibility with Claude Code v2.1.x plugin and skills systems, following official Anthropic documentation and format requirements.

### Fixed - Plugin Structure Compliance

- **Plugin manifest renamed**: `.claude-plugin/manifest.json` → `.claude-plugin/plugin.json` (official format)
- **Removed non-standard files**: `marketplace.json` moved out of plugin directory
- **Simplified plugin.json**: Now contains only official schema fields

### Fixed - Agent Name Conflicts

- **Renamed conflicting agents** to avoid collision with Claude Code built-ins:
  - `general-purpose` → `noe-general-purpose`
  - `statusline-setup` → `noe-statusline-setup`

### Fixed - Tool Validation (61 agents updated)

- **Removed invalid tools**: `LS` (use `Glob` instead), `MultiEdit` (use `Edit`)
- **All agents now use only valid Claude Code tools**: `Read`, `Grep`, `Glob`, `Bash`, `Write`, `Edit`

### Added - Model Specifications (61 agents)

- **Added `model` field to all agents** based on complexity:
  - `opus`: Orchestrators, architects, executives, strategists (10 agents)
  - `sonnet`: All other specialists and developers (51 agents)

### Changed - Description Format

- **Simplified descriptions**: Removed verbose "MUST BE USED when" and "Use PROACTIVELY when" patterns
- **Removed legacy syntax**: Eliminated all `@agent-` references (Claude Code v2 auto-selects agents)
- **Removed Examples sections**: Descriptions now follow official code-simplifier format
- **Removed contact/promotion sections** from agent files

### Added - New Workflow Skills (3)

- **feature-workflow**: Complete 7-phase development workflow (plan → implement → test → validate → simplify → review → document)
- **quick-fix**: Rapid 4-step bug fix workflow
- **pr-ready**: Enhanced PR workflow with git commit, push, PR creation, and optional release

### Added - New Framework Skills (7)

- **nodejs-patterns**: Async patterns, streams, worker threads, error handling
- **python-patterns**: Type hints, async/await, dataclasses, modern Python 3.12+
- **fastapi-patterns**: FastAPI best practices, dependency injection, async database
- **express-patterns**: Express.js middleware, error handling, authentication
- **typescript-patterns**: Advanced types, generics, utility types, type guards
- **vite-patterns**: Build configuration, plugins, optimization, testing
- **zustand-patterns**: State management, slices pattern, middleware, persistence

### Removed - Redundant Files

- `CHANGELOG_v3.1.0.md` - Content merged into main CHANGELOG.md
- `docs/SDK_ALIGNMENT_TODO.md` - All items completed
- `docs/SDK_ALIGNMENT_SUMMARY.md` - Redundant with SDK_COMPLIANCE_REPORT.md
- `marketplace.json` (root) - No longer needed with proper plugin.json

### Stats 📈

- **Total Agents**: 61 (unchanged)
- **Total Skills**: 20 → 27 (+7 skills)
- **Workflow Skills**: 0 → 3 (new)
- **Framework Skills**: 17 → 24 (+7)
- **Model-specified Agents**: 0 → 61 (100%)
- **Plugin Schema Compliance**: Full alignment with Claude Code v2.1.x

---

## [2025-10-28] - Agent Skills Integration (v3.0.0)

### 🎓 Major Release - Agent Skills System

This release introduces **Agent Skills** - a revolutionary approach to extending agent capabilities through procedural knowledge packages that use progressive disclosure to minimize context overhead while maximizing expertise.

### Added - Skills Infrastructure 📚

- **Agent Skills System** (`~/.claude/skills/`)
  - Progressive 3-level disclosure architecture (metadata → instructions → resources)
  - Executable Python/JavaScript code for deterministic operations
  - Modular expertise packages for domain-specific knowledge
  - Automatic skill discovery and loading by Claude based on task relevance
  - Zero context overhead until skill is needed

- **Official Anthropic Skills** (Automatically Installed)
  - **pdf** - PDF manipulation, form filling, extraction, merging
  - **docx** - Word document creation, editing, formatting
  - **pptx** - PowerPoint presentation generation and styling
  - **xlsx** - Excel operations with formulas, charts, data validation
  - **mcp-builder** - MCP server development guidance and templates
  - **webapp-testing** - Playwright-based UI testing automation
  - **skill-creator** - Interactive skill development assistant
  - **artifacts-builder** - Complex HTML artifacts with React/Tailwind
  - **canvas-design** - Visual art creation in PNG/PDF formats

- **Custom Nation of Elites Skills** (Included in Repo)
  - **django-patterns** - Django best practices, ORM optimization, REST API patterns
  - **react-patterns** - React architecture, hooks patterns, performance optimization
  - **security-audit** - OWASP Top 10 checklist, security hardening procedures
  - **github-actions** - CI/CD pipeline templates and deployment workflows

- **New Documentation**
  - `SKILLS.md` - Comprehensive Agent Skills system documentation
  - Skills integration section in `CLAUDE.md`
  - Skills overview in `README.md`
  - v3.0 migration guide in `MIGRATION_GUIDE.md`

### Changed - Enhanced Agent Capabilities 🚀

**Deployment Script Enhancement:**
- `scripts/deploy_agents.sh` now installs both agents AND skills
- Automatic cloning of Anthropic's official skills repository
- Skills validation and installation verification
- Optional skills installation with graceful fallback

**Agent Enhancements (Non-Breaking):**
- **Documentation Specialist** → Can now create/edit PDF, Word, PowerPoint, Excel
- **QA Engineer** → Can use Playwright for automated UI testing
- **Integration Specialist** → Can scaffold MCP servers with templates
- **Django Expert** → Accesses django-patterns for framework best practices
- **React Expert** → Accesses react-patterns for component architecture
- **DevOps Engineer** → Uses github-actions templates for CI/CD
- **Cyber Sentinel** → Uses security-audit checklists for vulnerability scanning
- **Chief Operations Orchestrator** → Uses skill-creator for new capability development

**Documentation Updates:**
- `CLAUDE.md` - Added comprehensive "Agent Skills Integration (v3.0)" section
- `README.md` - Added "Agent Skills System (v3.0)" with usage examples
- `MIGRATION_GUIDE.md` - Added v2.0 → v3.0 upgrade path
- Updated version to v3.0 in all documentation

### Technical - Skills Architecture ⚙️

**Progressive Disclosure Model:**
1. **Level 1 (Always Loaded)**: Skill name and description (minimal context)
2. **Level 2 (When Relevant)**: Full `SKILL.md` with procedures and guidance
3. **Level 3 (On-Demand)**: Additional resources, scripts, templates

**Code Execution Integration:**
- Skills can bundle executable scripts (Python, JavaScript)
- Deterministic operations bypass expensive token generation
- Scripts execute via Code Execution Tool without loading into context
- Example: PDF form extraction runs Python script without context overhead

**Agent + Skills Architecture:**
```
Agents (Who performs work)
  └─> USE Skills (What knowledge they access)
      └─> Progressive Loading (Only what's needed)
```

**Directory Structure:**
```
~/.claude/
├── agents/        # 45 specialized agents (unchanged)
└── skills/        # Skill library (NEW)
    ├── pdf/
    ├── docx/
    ├── xlsx/
    ├── django-patterns/
    ├── react-patterns/
    ├── security-audit/
    └── github-actions/
```

### Benefits - Why Skills Matter 🎁

1. **Context Efficiency**: Unlimited skill library without context bloat
2. **Specialized Knowledge**: Domain-specific expertise on-demand
3. **Deterministic Tools**: Executable code for reliable operations
4. **Modular Expertise**: Reusable knowledge packages across projects
5. **Composability**: Skills stack together for complex tasks
6. **Portability**: Same skills work in Claude.ai, Claude Code, and API

### Migration Path for v2.0 Users 🛤️

**Automatic Upgrade (Recommended):**
```bash
# Pull latest version
git pull origin main

# Redeploy (automatically installs skills)
bash scripts/deploy_agents.sh
```

**Manual Skills Installation:**
```bash
# Clone Anthropic's skills
git clone https://github.com/anthropics/skills.git /tmp/skills

# Install specific skills
mkdir -p ~/.claude/skills
cp -r /tmp/skills/document-skills/* ~/.claude/skills/
cp -r /tmp/skills/{mcp-builder,webapp-testing,skill-creator} ~/.claude/skills/

# Install Nation of Elites custom skills
cp -r skills/* ~/.claude/skills/
```

### Breaking Changes ❌

**None** - This release maintains full backward compatibility with v2.0:
- ✅ All 45 agents unchanged
- ✅ Agent names unchanged
- ✅ Directory structure unchanged (skills are additive)
- ✅ All invocation patterns still work
- ✅ No configuration changes required
- ✅ Skills are optional enhancement (agents work without them)

### Security Considerations 🔒

**Skills Security Model:**
- Skills can execute code and provide procedural guidance
- **Risk**: Malicious skills could introduce vulnerabilities
- **Mitigation**: Only install from trusted sources
- **Best Practice**: Audit skill contents before installation

**Trusted Sources:**
- ✅ Official Anthropic skills: `github.com/anthropics/skills`
- ✅ Nation of Elites custom skills: Included in this repo
- ⚠️ Community skills: Audit thoroughly before use

### Future Roadmap 🔮

- **v3.1**: Additional custom skills (Laravel, Vue, Next.js patterns)
- **v3.2**: Skills marketplace and community contributions
- **v3.3**: Agent self-modification (agents create/edit their own skills)
- **v4.0**: Skill composition and dependency management

---

## [2025-10-15] - Claude Code v2 Plugin System Migration (v2.0.0)

### 🎯 Major Release - Plugin System Integration

This release transforms Nation of Elites into a **Claude Code v2 plugin**, providing one-command installation, automatic updates, and seamless integration with the new Claude Code plugin ecosystem.

### Added - Plugin Infrastructure 🔌

- **Plugin Manifest** (`.claude-plugin/manifest.json`)
  - Complete metadata for 45 agents across 7 divisions
  - Version tracking (v2.0.0)
  - Feature flags for SDK compliance
  - Division structure documentation
  - Agent path mappings for automatic loading

- **Marketplace Configuration** (`.claude-plugin/marketplace.json`)
  - Official marketplace entry for public distribution
  - Multiple preset configurations (Full Suite, Core, Frontend, Backend, DevOps, AI/ML)
  - Category classification for easy discovery
  - Installation command variants
  - Support documentation links

- **Migration Guide** (`MIGRATION_GUIDE.md`)
  - Comprehensive v1.x → v2.0 upgrade path
  - Feature comparison table
  - Breaking changes documentation (none - fully backward compatible)
  - Common migration issues and solutions
  - Command translation reference

- **Contributing Guide** (`CONTRIBUTING.md`)
  - Community contribution guidelines
  - Agent development standards
  - Testing procedures
  - PR submission process
  - Style guide and best practices

### Changed - Installation & Invocation Patterns 🚀

**Installation Methods:**
- **Recommended**: Automated deployment script: `bash scripts/deploy_agents.sh` (works immediately for all users)
- **Plugin System**: Clone to `~/.claude/plugins/nation-of-elites/` or `/plugin install` when marketplace is indexed
- **Manual**: Direct copy to `~/.claude/agents/` (still fully supported)

**Agent Invocation:**
- **NEW (Recommended)**: Natural language - Claude automatically selects agents via Task tool
  ```bash
  claude "Design the system architecture for this microservices platform"
  # Automatically spawns solution-architect
  ```
- **Legacy**: Explicit agent mentions still supported for backward compatibility
  ```bash
  claude "Use @agent-solution-architect to design the system architecture"
  ```

### Documentation Updates 📚

**README.md:**
- Updated Quick Start with plugin installation as primary method
- Added v2 vs v1 installation comparison
- New "Using the Agents" section with natural language examples
- Plugin verification instructions

**CLAUDE.md:**
- Added plugin installation section with `/plugin` commands
- Updated agent invocation patterns (v2 vs v1)
- Added verification steps for plugin loading
- Updated communication protocols (Task tool vs @agent mentions)
- Comprehensive usage examples for both invocation patterns

**New Documentation:**
- `MIGRATION_GUIDE.md` - v1 to v2 upgrade guide
- `CONTRIBUTING.md` - Community contribution guidelines
- `.claude-plugin/manifest.json` - Plugin metadata
- `.claude-plugin/marketplace.json` - Marketplace configuration

### Technical - Plugin System Integration ⚙️

**Backward Compatibility:**
- ✅ All 45 agents unchanged
- ✅ Agent names unchanged
- ✅ Directory structure unchanged
- ✅ Explicit `@agent-name` invocation still works
- ✅ Manual installation still supported

**New Capabilities:**
- **Plugin Management**: Enable/disable per project with `/plugin enable|disable`
- **Automatic Updates**: Plugin system handles version updates
- **Reduced Context**: Plugin toggling reduces context overhead
- **Marketplace Discovery**: Listed in Claude Code plugin marketplace
- **Installation Verification**: `/plugin list` shows active plugins

**Installation Paths:**
- **Plugin (v2)**: `~/.claude/plugins/nation-of-elites/`
- **Manual (v1)**: `~/.claude/agents/` (legacy, still supported)

### Benefits - Why Upgrade to v2 Plugin System 🎁

1. **Faster Setup**: `/plugin install` vs multi-step manual deployment
2. **Auto Updates**: Plugin system handles updates automatically
3. **Better UX**: Natural language invocation vs explicit agent mentions
4. **Context Control**: Toggle plugins on/off to reduce overhead
5. **Discovery**: Browse in plugin marketplace
6. **Community**: Easier for others to find and install

### Migration Path for Existing Users 🛤️

**Recommended for All Users:**
```bash
# Clone the latest version
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites

# Deploy (overwrites v1.x with v2.0)
bash scripts/deploy_agents.sh
```

**Alternative - Plugin Installation (when marketplace is live):**
```bash
# Clone to plugins directory
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git ~/.claude/plugins/nation-of-elites

# Or from marketplace (when indexed)
/plugin install advisely/claude-code-agents-team-nation-of-elites
```

See `MIGRATION_GUIDE.md` for detailed instructions and options.

### Breaking Changes ❌

**None** - This release maintains full backward compatibility with v1.x:
- Manual installation still works
- Explicit agent mentions still work
- All agents unchanged
- No configuration changes required

Users can choose to adopt plugin installation at their convenience.

---

## [2025-09-29] - Claude Agent SDK Full Alignment (v1.x)

### Added - SDK Alignment Features ⭐
- **Subagent Coordination**: Chief Operations Orchestrator can now spawn 3-5 temporary, task-specific subagents for parallel information gathering
  - Isolated context windows for each subagent
  - Descriptive naming convention (e.g., `subagent-search-logs-morning`)
  - Explicit lifecycle documentation (Created → Execute → Report → Terminate)
- **Context Compaction**: Automatic summarization triggers at 80% context usage
  - Program Manager, Product Manager, and Chief Operations Orchestrator equipped with compaction strategies
  - Information hierarchy: Critical → Important → Archivable
  - Before/after compaction examples with quantifiable token savings (47% reduction)
- **File System Context Engineering**: New comprehensive guide (CONTEXT_ENGINEERING.md)
  - Bash command patterns for efficient large file handling (grep, head, tail)
  - Hot/warm/cold file organization strategies
  - Subagent patterns for parallel file processing
- **MCP Integration**: New Integration Specialist agent for Model Context Protocol servers
  - Relocated to 07_Orchestrators as cross-cutting coordinator
  - Covers 15+ external services (Slack, GitHub, Google Drive, Jira, databases)
  - OAuth flow handling and authentication management
- **Visual Feedback Loops**: Enhanced Visual Regression Specialist
  - Development-time visual verification checkpoints
  - Screenshot-based validation during UI development
  - Multi-viewport testing with parallel subagents
- **Code Generation Priority**: Backend Developer emphasizes code over configuration
  - Generate vs Configure philosophy
  - Automation as code, rules as code, infrastructure as code

### Changed
- **Integration Specialist**: Moved from `05_SecOps_and_Infrastructure_Division/` to `07_Orchestrators/`
  - Recognized as cross-cutting coordination role
  - Division 05: 7 agents → 6 agents
  - Division 07: 2 agents → 3 agents (Tech Lead, Team Configurator, Integration Specialist)
- **Chief Operations Orchestrator**: Enhanced with subagent coordination and context compaction capabilities
- **Program Manager**: Added context management triggers and subagent spawning patterns
- **Product Manager**: Added context management triggers and parallel market research patterns
- **Visual Regression Specialist**: Expanded mission to include development-time feedback
- **Backend Developer**: Added "Code Generation First" approach section

### Documentation
- **New Files**:
  - `CONTEXT_ENGINEERING.md` - Comprehensive context management best practices
  - `SDK_ALIGNMENT_SUMMARY.md` - Complete implementation summary
  - `SDK_ALIGNMENT_TODO.md` - Implementation tracking document
  - `SDK_COMPLIANCE_REPORT.md` - Final 10/10 compliance certification
- **Updated Files**:
  - `README.md` - Added SDK aligned features section, updated agent counts
  - `CLAUDE.md` - Added 07_Orchestrators section, updated organizational structure
  - `AGENT_WORKFLOW.md` - Added SDK alignment features appendix
  - All modified agent files with context management and delegation patterns

### Technical
- **SDK Compliance Score**: 9.5/10 → 10/10 ⭐⭐⭐⭐⭐
- **Agent Count**: 45 specialized agents (no change, but Integration Specialist relocated)
- **Architecture Improvements**:
  - Temporary subagent model with clear lifecycle management
  - Practical before/after compaction examples with token metrics
  - Integration Specialist positioned as orchestrator for clarity
- **Best Practices Alignment**:
  - ✅ Agent Feedback Loop (complete)
  - ✅ Subagent Parallelization (complete with lifecycle)
  - ✅ Context as File System (complete with examples)
  - ✅ MCP External Services (complete with orchestrator)
  - ✅ Visual Feedback (complete with dev-time checkpoints)
  - ✅ Code Generation Priority (complete)
  - ✅ Context Compaction (complete with examples)

### Rationale
This major release achieves **full alignment** with Anthropic's Claude Agent SDK best practices while preserving the unique "Nation of Elites" hierarchical structure. Key improvements focus on:
1. **Efficiency**: Parallel processing through subagents, context compaction for longer sessions
2. **Integration**: MCP support for seamless external service connections
3. **Quality**: Real-time visual feedback, code generation emphasis
4. **Clarity**: Explicit agent roles, temporary vs permanent agent distinction

---

## [2025-09-27] - Ant Design UI Specialist Addition

### Added
- **antd-ui-developer** - New Framework Specialist for Ant Design React UI development
  - Deep expertise in Ant Design component customization and theming
  - Enterprise-grade interface design patterns and best practices
  - Integration with existing React specialists (react-expert, react-typescript-expert)
  - Medium-Low complexity thinking budget (200-300 tokens)
  - Automatic documentation update capabilities

### Changed
- **Nation of Elites workforce expansion**: 44 → 45 specialized agents
- **Engineering Division**: 20 → 21 agents total
- **Framework Specialists**: 13 → 14 specialist agents
- **Enhanced Specialization**: Added Ant Design UI expertise to the team capabilities

### Technical
- Added comprehensive delegation patterns for React ecosystem coordination
- Implemented proper YAML frontmatter and agent format standards
- Integrated automatic documentation update mechanisms
- Established thinking policy compliance with orchestrator budgets

### Documentation
- Updated CLAUDE.md organizational structure and agent counts
- Updated Framework Specialists listing with antd-ui-developer
- Updated Quality Metrics to reflect expanded team capabilities
- Created CHANGELOG.md for tracking future modifications

---

**Orchestration Completed**: chief-operations-orchestrator successfully delegated agent creation and documentation updates per approved business directive.
