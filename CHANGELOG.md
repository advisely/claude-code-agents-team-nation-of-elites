# Changelog

All notable changes to the Nation of Elites multi-agent system will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [5.4.2] - A Lock on the Goal, Not Only on the Files (2026-12-31)

The scope lock checked which files were touched, not whether the work still served the
goal. Two long sessions drifted without leaving it: one built and polished a part for
every app of an approved plan before any of it gave a visible result, the other grew a
documentation item into rewriting a parser, one reasonable widening at a time.

### Added
- **Every item names one result a person can see** (`lock --result "ID=..."`) and shows it
  once on real data (`prove <ID> result`). Until then the lock refuses review agents,
  review skills and the simplify, review, security and mutation proofs. The skill asks
  for one path first: work for several apps is several items.
- **An item that stands still stops.** After three commits to its files without the
  result, and after three more once it was shown, edits are refused until the owner
  speaks. Commits always stay possible, so no work is stranded.
- **Two reviews per item:** one combined review of the changed lines and one recheck.
  Once every item is closed, the gate has two of its own.
- `approve more: <ID> rounds`, `reviews` or `files`: the owner raises one limit, once.

### Fixed
- **`approve scope: <ID>` no longer switches the widening limit off.** The message that let
  an item in also removed its limit of three widenings for the rest of the cycle.
- **A finished item's files close** when it is done, and open again for the gate. They used
  to stay editable during every later item.
- **`status` no longer calls proofs stale when the folder is on another branch.** It names
  the branch that holds them. Tags, deploys and `finish` are still refused there.
- **No hook alarm in a normal terminal,** where the hook can never be seen.

### Changed
- `release-cycle` asks for one combined review in place of separate simplify, review and
  security passes over the same lines. A real bug outside the item's own lines goes to
  `KNOWN_ISSUES.md`, also when a review finds it.
- An item locked by an older version names no result and gets none of the new limits
  except the widening limit and the closed files, so updating does not strand a cycle.

### Changed files
- `skills/release-cycle/`: `SKILL.md`, `scripts/scope.mjs`, `scripts/scope.test.mjs`
- `tests/lock/scope.property.test.mjs`, `scripts/published-skills.txt`
- `README.md`, `SKILLS.md`, `docs/rules/skills-integration.md`, `REFACTOR.md`,
  `KNOWN_ISSUES.md`, `CHANGELOG.md`, `.claude-plugin/plugin.json`

## [5.4.1] - Refactor Map and a Lock That Is Never Silently Off (2026-12-28)

There is no v5.4.0.

### Fixed
- **The scope lock no longer switches itself off when Node is missing (KI-064).**
  Without `node` on the PATH that Claude Code started with, the hook of
  `release-cycle` could not start, and Claude Code let every edit, commit, push,
  tag and deploy through. The tool-call hook now carries `onFailure: block`, so a
  hook that cannot run refuses the call and says why. `lock` and `start` refuse
  while the hook is not running, and the message names both causes and what to do.
  What closes a cycle (`prove`, `done`, `block`, `audit`, `finish`) still works.

### Added
- **`release-cycle` creates and keeps a `REFACTOR.md` in your project (KI-062).** A
  map of the code by section and block, named by file and functions: what each block
  has been through (simplify, review, security review, tests of the expected path, the
  wrong ones and the limits, mutation, failure handling, performance), on which date
  and in which version, and where a pass is still owed. It is filled from the proofs
  the lock already records. `CLAUDE.md` links to it and to `KNOWN_ISSUES.md`, and each
  fact lives in one of the three files. The form is
  `skills/release-cycle/refactor-template.md`.
- **`finish` refuses until the map is updated** after the last item that changed files
  was closed, so a new, empty map does not pass. `--nothing-open` does not lift that.
  Writing the map is always in scope and makes no proof stale; like `KNOWN_ISSUES.md`, it cannot be the roadmap.
- **Both deploy scripts warn when Node 18 or later is not on the PATH.** The exit
  code and the files deployed stay the same. An elevated Windows run does not look
  for Node, and a root run starts it only when no other account can change it.

### Changed
- **Mutation tests are no longer asked for with every feature** (the owner's decision of
  2026-12-28: they take hours and add up). `release-cycle` asks for them only when an item
  comes from `KNOWN_ISSUES.md`, or is a pass over the code that names `REFACTOR.md`. For
  other items the Mutation column of the map is the waiting list. Tests, simplify, review,
  security and the gate stay required for every item.
- This repository's `REFACTOR.md` follows the new form: function names in place of
  line ranges that went stale (KI-060).

### After you update
- The first cycle in a project without a `REFACTOR.md` creates one, and `finish` asks
  for it. If your project already uses a `REFACTOR.md` or a `docs/refactor/` folder for
  something else, tell the session: the skill asks before it touches them, but the lock
  treats those paths as the map. Install Node 18 or later before starting `/release-cycle`.
- Not tested in this release: an elevated Windows deploy and PowerShell 7 (KI-069;
  GitHub CI is no longer run).
- Open: KI-063 (nothing checks yet that the map is complete), KI-065 to KI-069.

## Documentation Sweep (2026-12-28), released with 5.4.1

Docs only: this part changed no script, skill, agent or manifest.
Closes KI-048. What it left open is in `KNOWN_ISSUES.md` (KI-036, KI-061).

### Changed
- **New banner.** `assets/banner.jpg`, rendered from `assets/banner.html`,
  replaces `banner.jpeg`, `banner_v2.jpeg` and `banner.png`. The old image
  still announced "74 active agents across 12 divisions". The new one names no
  version, model or count, so a release does not make it wrong.
- **README.md rewritten around what v5 ships.** A "What You Get" table (the two
  gates, `pipeline-quality`, `release-cycle` with its enforced quality steps,
  `council-of-experts`, the build pipelines, the deploy scripts, the record of
  open items), a table of the deploy exit codes, what a deploy never touches,
  one models section by alias, a table of where it runs and what CI tests, and
  links to `KNOWN_ISSUES.md`, `REFACTOR.md` and `SECURITY.md`. Removed: the
  model version badges, the table of Claude Agent SDK features with figures
  nobody here measured ("47% token reduction", "<15 agents"), and the claim
  that everything works identically on macOS. The skills library is grouped
  into five sets that add up to 35 (the old "More Skills (11)" held 12).
- **Model versions are named in one file (KI-048).** `README.md`, `SKILLS.md`,
  `docs/rules/orchestration.md` and `docs/rules/standards.md` now say `opus`,
  `sonnet` and `haiku`. The steering notes for the current models and the rows
  that say which Claude Code release moved which alias went from
  `orchestration.md` to `docs/rules/sdk-compliance.md`, which says at its top
  that it is the dated reference. The duplicate SDK migration notes in
  `standards.md` became a pointer to it. The toolkit's own briefing rules stay
  in `orchestration.md` under *Steering*.
- **`docs/rules/sdk-compliance.md`** no longer gives itself a compliance score
  or claims "complete alignment" (part of KI-036).
- **`docs/rules/release-process.md`**: the model-release pattern now says to
  update that one file and the deploy scripts' version floor.
- **`SKILLS.md`**: "NEW in vX" labels became "since vX", `react-patterns` no
  longer says "Composition API", a v5.3 entry was added to the history, a
  mislabelled link and the "Agent Skills v3.0" footer were fixed.
- **`CONTRIBUTING.md`**: loading a clone as a plugin uses `claude --plugin-dir`
  (`/plugin install <path>` was wrong), an "Automated Checks" section names
  the scripts to run (`check-version-consistency.sh`, `gen-published-skills.sh`,
  the deploy and lock suites), the checklist asks for the regenerated
  fingerprints, a pull request template that does not exist is no longer
  mentioned, and vulnerabilities point to `SECURITY.md`.
- **`docs/CONTEXT_ENGINEERING.md`**: two v4 role names and a 200K context
  figure removed.
- **The README now says what a deploy does not back up**: an edit to one of
  the two agent files is overwritten (KI-054). Found by the fact-check of this
  sweep.
- **`KNOWN_ISSUES.md`**: KI-048 deleted, KI-036 updated, KI-061 added.
  **`REFACTOR.md`**: the row for rules and guides updated.

## [2026-12-27] - Quality Steps Are Enforced (v5.3.0)

Three rows of `KNOWN_ISSUES.md` (KI-045, KI-046, KI-047), the first step of
the order of work in `REFACTOR.md`. What this release found and left open is
in `KNOWN_ISSUES.md` again.

### Changed behaviour to know about
- **`release-cycle` asks for proof of each quality step (KI-045).** An item
  closes, and a cycle is tagged, deployed and finished, only when `tests`,
  `simplify`, `review`, `security` and `mutation` each have a recorded proof
  for every item, and `gate` for the cycle:
  `prove <ID> <step> --proof "..."` (`tests` also needs `--red "..."`, the
  proof that a regression test fails without the fix) and
  `prove gate --proof "..."`. A text that says the step was not run is
  refused. A step is left out only by the owner, who types
  `approve skip: <ID> <step>` (or `approve skip: gate`); the lock tells Claude
  how it read the message and Claude repeats it. A skip is shown as a skip,
  never as a pass, and a cycle with a skip cannot finish as "nothing open".
  A `review`, `security` or `gate` proof goes stale when a file it covered
  changes or goes away afterwards. Subagents cannot record proofs or close
  items.
- **The lock's guard sees more.** Tags and deploys are refused while proofs
  are missing: `git tag`, `gh release create`, a push that carries tags,
  `publish`, and a deploy-named script run through `node`, `npx`, `python`
  and the like. Syntax checks of a deploy script (`bash -n`, `node --check`),
  its `--help`, and test scripts stay free.
- **A deploy stops before it replaces a skill you edited (KI-047).** Both
  deploy scripts compare each installed skill that carries one of our names
  with the source, with every published version (`scripts/published-skills.txt`)
  and with what the last deploy wrote (`.noe-skill-prints` in the install). A
  skill that matches none of them was edited on that machine: the install is
  left untouched and the run ends with **exit code 5**, naming the skills.
  `--keep-local-skills` (`-KeepLocalSkills`) deploys everything else and
  leaves them; `--replace-local-skills` (`-ReplaceLocalSkills`) backs them up
  and installs ours. `--force-wipe` alone does not override the stop. Until
  now such a skill was overwritten without a word. A skill the toolkit no
  longer ships is still removed, after the backup of the skills folder.
- **The security gate of `pipeline-quality` has four parts.** Step 4d scans
  for secrets with gitleaks: the commits of the branch, what is staged, and
  the uncommitted files. Any finding blocks.

### Added
- **Pipeline steps (KI-046), in `pipeline-quality`:** a Tool Matrix (each
  audit tool runs once, at the step that owns it), shellcheck and hadolint at
  Step 1, squawk on new SQL migrations, mutation tests scoped to the changed
  decision logic and property tests, a visible-and-usable check with axe at
  360, 768 and 1280 px in every supported language, and a Trivy scan.
- **In both `pipeline-full-build-*` skills:** a docs freshness, board sync and
  release completion step (11c cloud, 13c desktop), a 24-hour cleanup limited
  to this project's own things, and a final summary for every release.
- **A local rules file.** The three pipeline skills read `OPERATING_RULES.md`
  from the project root or from `~/.claude/` when it exists. It may add steps
  and never removes one. In a clone of someone else's project it is shown to
  the owner before it is followed.
- **`scripts/gen-published-skills.sh`** writes and checks
  `scripts/published-skills.txt` from every tag and the work tree; CI fails
  when the list is out of date, and now runs when any skill changes.
- **Audit tools for this repo's own code:** Stryker and fast-check for the
  lock (`package.json`, `stryker.config.json`, `tests/lock/`),
  `scripts/mutation-check.mjs` for the Bash and PowerShell deploy scripts
  (line ranges, never as root outside a throwaway container), and
  PSScriptAnalyzer (errors) in the Windows CI job. `npm test` runs in every
  CI job. They are development tools: nothing of them is deployed.

### Changed
- Cloud pipeline: host-wide housekeeping on the server (journal, old logs,
  build cache) is for a server that serves this app alone; on a shared server
  it is skipped. Step 7b does not lint a Dockerfile again that Step 1 already
  linted unchanged.

- **CI no longer runs on macOS** (owner's decision of 2026-12-28). On release day
  GitHub's macOS runners did not pick the job up three times. The Bash deploy
  keeps its code for the older Bash and the BSD tools, but nothing tests it
  there any more, and the code v5.3.0 added never ran on macOS (KI-030).

### Tests
- Lock: 40 new tests (74 in all), 6 property tests with fast-check. Each new
  behaviour has a test that fails on the v5.2.0 script.
- Bash deploy suite: 76 new checks (502 in all). PowerShell suite: 56 new
  checks. The new cases fail on the v5.2.0 scripts.
- `scripts/mutation-check.mjs`: 23 tests.
- **Fixed in the PowerShell suite:** an error that stopped the run part-way
  skipped the remaining cases and the run still ended green. It now fails and
  names the case. The mutation check of the PowerShell deploy found it.
- One code review and one security review over the whole release, one fix
  round; mutation tests on the decision logic only. What they left open is in
  `KNOWN_ISSUES.md`.

### Files
`skills/release-cycle/scripts/scope.mjs`, `skills/release-cycle/scripts/scope.test.mjs`,
`skills/release-cycle/SKILL.md`, `skills/pipeline-quality/SKILL.md`,
`skills/pipeline-full-build-cloud/SKILL.md`, `skills/pipeline-full-build-desktop/SKILL.md`,
`skills/pr-ready/SKILL.md`, `skills/security-audit/SKILL.md`,
`scripts/deploy_agents.sh`, `scripts/deploy_agents.ps1`, `scripts/test-deploy.sh`,
`scripts/test-deploy.ps1`, `scripts/gen-published-skills.sh` (new),
`scripts/published-skills.txt` (new), `scripts/mutation-check.mjs` (new),
`scripts/mutation-check.test.mjs` (new), `scripts/PSScriptAnalyzerSettings.psd1` (new),
`tests/lock/scope.property.test.mjs` (new), `package.json` (new),
`package-lock.json` (new), `stryker.config.json` (new), `.gitignore`,
`.github/workflows/tests.yml`, `docs/rules/release-process.md`, `README.md`,
`SKILLS.md`, `CHANGELOG.md`, `KNOWN_ISSUES.md`, `REFACTOR.md`,
`.claude-plugin/plugin.json`.

## [2026-12-26] - The Known Issues Are Closed (v5.2.0)

Every row that `KNOWN_ISSUES.md` held after v5.1.0 (KI-001 to KI-024) is
fixed, tested or reviewed in this release. What it found and left open is in
that file again.

### Changed behaviour to know about
- **`approve scope:` fails closed (KI-014).** One ID per comma, alone, on one
  line is the sure form: `approve scope: V-1, V-2`. Only the first line is
  read. Words after an ID and ` - `, `:` or `(` are still yours and end the
  list, but the ID counts only when those words plainly go on
  (`V-2 - also ...`, `V-2 - yes`). The whole message is set aside, earlier
  IDs included, by a refusing or doubting word (`except`, `not`, `but`,
  `if`, ...), a question, a sentence about an ID, free text beside an ID, or
  a later part that begins by backing out: `V-1, all except V-2`,
  `V-2 - declined`, `V-2 - yes, but not yet` and `V-1, scrap that` approve
  nothing. A free-text title is approved only as that exact text; it goes in
  double quotes when it holds a refusing word or stands beside an ID. The
  lock tells Claude how it read the message (IDs, titles, what voided it,
  what it did not read, which earlier approvals still stand), and Claude
  repeats that to you. It is a word list, so a refusal in words it does not
  know can still pass: read the reading. An approval sent as the first
  message after a finished cycle is no longer lost.
- **`finish` refuses while a file inside the scope is uncommitted (KI-022)**,
  because nothing can be committed after it. A staged change counts, and so
  does a file that was already changed at the lock once the cycle changes it
  again. `finish --leave-uncommitted` leaves them on your word and lists
  them.
- **An agent that another plugin also provides is a note, not an overlap
  (KI-017).** Plugin agents are called with their prefix
  (`feature-dev:code-reviewer`), so they do not clash with the gate. The
  deploy lists them, counts 0 for them, and `--strict` no longer fails on
  them. Still counted: this toolkit's own plugin beside the copied files, a
  same-name agent file that is not from a plugin, and every skill and command
  overlap.
- **The deploy is stricter as root.** It refuses a target, cache, `HOME` or
  `TMPDIR` that does not exist yet below a directory open to other accounts
  (even a sticky one such as `/tmp`), a `..` after a part that does not
  exist, a path with a control character, and a path that two accounts
  control or that an ACL opens. An install that was accepted before, such as
  a home that a shared group can write to, can now be refused with exit 4.
  A root run no longer honours any `GIT_*` variable (for example
  `GIT_SSH_COMMAND` for a private `--repo-url`), and it does not run or read
  a `claude`, `semgrep` or git settings file that other accounts can write.
- **A handed-over run prints its output when it ends**, not live.
- **The oldest Claude Code accepted is 2.1.354**, the first whose `opus` and
  `sonnet` resolve to Opus 5.6 and Sonnet 5.6.
- **The plugin hook that printed "consider running /pr-ready" after every
  edit is gone (KI-016).**

### Fixed: `release-cycle` lock
- The hook is registered for the Monitor tool, which the script already
  checked (KI-021).
- Quotes do not shield an ID from refusing words around it, and a comma
  inside quotes does not split a piece (found by the automated checks of
  this release's commits).
- A command that stages and commits in one go (`git commit -am`) is refused
  while a file outside the scope is changed, also when that file was already
  changed at the lock; it used to slip into the commit (found in review).
  An untracked file from before the lock does not block `git commit -a`,
  which cannot take it.
- A file renamed and staged before the lock is no longer reported by
  `finish` as this cycle's uncommitted work: its old path now counts as
  changed before the lock, like its new one (found by the simplify pass).

### Fixed: both deploy scripts
- **A different `--repo-url` (`-RepoUrl`) was silently ignored when a repo
  cache from an earlier deploy existed**: the cache was updated from the
  address it was first cloned from, and that source was deployed again. A
  cache whose origin is not the address given is now replaced, with a
  warning. A folder you name yourself with `--repo-dir` (`-RepoDir`) may
  be a checkout of yours and is never replaced. In Bash it is left exactly
  as it is whenever it holds another address, cannot be fast-forwarded or
  is no clone at all (it used to be deleted and cloned again), and that run
  clones into a private folder, so what is installed is still what
  `--repo-url` names. PowerShell keeps such a folder too, but updates and
  deploys from it, with a warning. Found by deploying this release from a branch onto a machine
  that still had the v5.1.0 cache; v5.1.0 has the defect too.

### Fixed: Bash deploy
- Answering "y" to the first official plugin no longer ends the script
  before the summary and the `--strict` check (KI-001).
- The hand-over has its own 30-minute limit where `timeout` is missing,
  reads only regular files, and ends the whole process group when the run
  ends or is cut off (KI-007).
- POSIX and macOS ACLs count in the owner check; one that cannot be read is
  treated as unsafe (KI-008). Descriptors above 2 are closed before the
  switch (KI-009). The staged source is readable by the account only, with
  modes set while root owns it and ownership changed last (KI-010). Root
  does not probe through another account's links (KI-011). C1 and bidi
  control characters are stripped without breaking UTF-8; without perl, no
  byte outside ASCII gets through (KI-012).
- From this release's own reviews: the shared-group check no longer relies
  on `find -gid` (it failed open on BusyBox); a stage that cannot be removed
  is a warning and does not end the run; root does not read a plugin
  manifest another account controls; the installer script a handed-over run
  executes is root-owned, the source copy is the account's; the
  retired-name warning skips names you define as agents yourself; a failed
  clone does not print a password from the URL.
- macOS: `chown` and `chgrp` get account and group names, because the
  numeric ids of `nobody` are refused there (found by the Mac runner).
- From the review of the v5.0.1 fixes that no reviewer had read (KI-020):
  the path rules above; `GIT_*` variables are dropped under `sudo` and
  root's git ignores a settings file another account controls; a mirror or
  proxy address with a query, a fragment or an `@` is not passed to another
  account's run; when the mirror is held back, official skills are not
  installed there (a token
  inside a URL path cannot be recognised: do not use such a mirror URL for a
  root deploy); `claude` and `semgrep` are not run as root from a place
  another account controls.

### Fixed: PowerShell deploy
- Links inside the managed folders are never followed: not by the backup,
  the copy, the purge of retired files or the removal of empty folders
  (KI-002). A linked folder under `agents` or `skills` is therefore no longer
  backed up, listed or validated.
- A backup that fails for one install no longer stops the others; the run
  goes on, ends with exit 1 and names the install (KI-003).
- A repo cache that another account can write to, or one in a `TEMP` outside
  your profile, is not used: the clone goes to a private folder that is
  removed when the run ends (KI-004).
- An elevated run always clones fresh into a private folder under
  `ProgramData` that only SYSTEM and administrators can touch (not under
  the user's `TEMP`, where the same user's other programs could swap it).
  `-RepoDir` and an existing cache are not used there; a warning says so.
  Its git calls get an empty home and settings file and no hooks, so the
  user's own `.gitconfig` is not obeyed: a proxy or URL rewrite set there
  does not apply to an elevated run (the system-wide git settings do).
  `GIT_*` variables are dropped. Official skills are cloned into a private
  folder too.
- A failed validation exits 2, as documented (it exited 1). A failed
  `-ForceWipe` backup no longer leaves an install without its agents: both
  backups are written before anything is deleted. A failed clone does not
  print a password from the address.
- A link on the way to a target is refused when the run is elevated too,
  for folders and for the two manifest files. This includes folders that a
  cloud-sync client replaces by placeholders.
- "Your own profile" is read from the account's token, not from
  `USERPROFILE`, so a changed variable cannot widen it. `-ListHomes` lists
  only what it would deploy to, and `-AllHomes` says what it left out.
- A repo cache or a home written with short (8.3) names no longer cuts
  relative paths wrong, which had made identical files look different
  (found by the Windows runner).
- An agent of another plugin that shares a name is a note (KI-017), and a
  `CLAUDE.md` that names retired agents is reported (KI-018), as in Bash:
  only a plugin named exactly `noe` or `nation-of-elites` counts as this
  toolkit, and names you define as agents yourself are not reported.

### Added
- **A deploy warns when a `CLAUDE.md` still names retired v4 agents (KI-018)**:
  the install's own file and, for your own install, the one where the deploy
  was started. It names the file and up to five names and points to
  MIGRATION_GUIDE.md. It changes nothing. The names are in
  `scripts/retired-agents.txt`.
- **`pr-ready`, `quick-fix`, `feature-workflow` and the three pipelines
  record what stays open in `KNOWN_ISSUES.md` (KI-019)**, with the same
  rules as `release-cycle`. The full-build pipelines no longer carry review
  follow-ups to `PLAN.md`.
- **`SECURITY.md` (KI-023)**: report a vulnerability through GitHub's
  private vulnerability reporting, which is now switched on for the repo.
- **CI (KI-006, KI-002, KI-005)**: `.github/workflows/tests.yml` runs the
  lock tests and the deploy suites on GitHub's Linux, macOS and Windows
  runners, the Bash suite also as root and the PowerShell suite as a real
  administrator under Windows PowerShell 5.1 and PowerShell 7. It starts
  only when a script, a test or the workflow changes, or by hand.
- Tests for `--all-homes` discovery, the target chosen under `sudo`, and
  links swapped during a hand-over (KI-013).

### Examples made neutral
- `pipeline-full-build-cloud` and two design notes under `docs/superpowers/`
  now use neutral example names (`myapp`, app A, app B) and addresses from
  the documentation range (`203.0.113.x`). No procedure text changed.

### Model notes (KI-015)
- `docs/rules/orchestration.md` and `docs/rules/sdk-compliance.md` are
  rewritten for Opus 5.6 and Sonnet 5.6. A behaviour claim stays only if
  Anthropic's 5.6 pages document it or a probe here showed it; each says
  which. Removed, among others: the Sonnet "reviewer sprawl" note and the
  Opus "a progress update ends the turn" note as model behaviour (the rule
  to check the checklist stays). The two files are about 9 KB smaller.
- Measured on 2026-12-26 with Claude Code 2.1.358 (13 short headless runs):
  the three aliases; thinking stays on with `MAX_THINKING_TOKENS=0` on both
  models; a request to print reasoning is refused on both; two small Sonnet
  tasks showed no questions and no unasked files. Not measured: long tasks,
  Opus delegation, effort comparisons.

### Tests
All counts are from the last commit that changed a script or a test.
- **Lock** (`node --test`): 34 tests, 33 pass, 1 skipped, on this machine
  and on the Linux, macOS and Windows runners.
- **Bash deploy suite:** Linux runner 231 passed as a user and 422 as root;
  macOS runner 214 and 402 (15 skip lines for tools macOS lacks); local run
  as root 426. 0 failed everywhere.
- **PowerShell deploy suite:** Windows runner, elevated, 310 passed, 0
  failed, 6 skipped on Windows PowerShell 5.1 and on PowerShell 7; local
  run without elevation on Windows PowerShell 5.1, 275 passed, 0 failed, 2
  skipped. The cases that skip under elevation run in the local run.
- **Static checks:** `bash -n`, `shellcheck -S warning`, the PowerShell
  parser on both scripts, gitleaks, Trivy, version consistency and
  `verify-consolidation.sh`: all clean.
- **Reviews:** two rounds each by `code-reviewer` and `cyber-sentinel`.
- **Simplify pass:** by an agent that did not write the code, on the lock
  and both deploy scripts. Ten findings: four small ones applied (dead or
  repeated lines, no behaviour change), six deferred, and one defect
  fixed (the rename above).
- **Mutation check of the lock:** 32 single changes made by hand to the
  logic this release touched (approval reading, commit checks, unlock),
  each run against the lock tests. 21 were caught at first; the 11 that
  were not were all in the approval reading, and tests were added until
  every one of the 32 is caught. No mutation tool was used, and the
  deploy scripts had no mutation check.
- **Not run:** PowerShell 7 without elevation. See
  [KNOWN_ISSUES.md](KNOWN_ISSUES.md) for this and for the systems no run
  covered.

### Files
`skills/release-cycle/scripts/scope.mjs`, `skills/release-cycle/scripts/scope.test.mjs`,
`skills/release-cycle/SKILL.md`, `skills/pr-ready/SKILL.md`,
`skills/quick-fix/SKILL.md`, `skills/feature-workflow/SKILL.md`,
`skills/pipeline-quality/SKILL.md`, `skills/pipeline-full-build-cloud/SKILL.md`,
`skills/pipeline-full-build-desktop/SKILL.md`, `scripts/deploy_agents.sh`,
`scripts/deploy_agents.ps1`, `scripts/test-deploy.sh`, `scripts/test-deploy.ps1`,
`scripts/retired-agents.txt` (new), `.github/workflows/tests.yml` (new),
`SECURITY.md` (new), `hooks/hooks.json` (removed), `docs/rules/orchestration.md`,
`docs/rules/sdk-compliance.md`, `docs/rules/release-process.md`, `KNOWN_ISSUES.md`,
`CLAUDE.md`, `SKILLS.md`, `README.md`, `.claude-plugin/plugin.json`.

## [2026-12-26] - Known Issues Are Part of Every Release Cycle (v5.1.0)

No change to the agents or the deploy scripts.

### Added
- **`release-cycle` records what stays open.** At the start of a cycle the skill
  reads the project's `KNOWN_ISSUES.md` beside the roadmap; a known issue
  enters the scope as a roadmap row or with `approve scope: <its ID>`. At the
  close, every item the cycle noticed and did not fix gets a row there (the
  file is created if missing), fixed rows are deleted, and CLAUDE.md links to
  the file.
- **The lock checks it.** `finish` refuses until `KNOWN_ISSUES.md` is a
  committed regular file at the repo root whose content changed in the cycle.
  An old file, an uncommitted edit, a deleted file or a link does not count.
  `finish --nothing-open` closes a cycle that leaves nothing new open and
  prints that it was closed on that word; it is refused while an item is
  blocked or the file has uncommitted changes, and it is not pre-approved, so
  the owner may be asked.
  `KNOWN_ISSUES.md` is always inside the lock, so it can be written whatever
  the locked paths are, and it cannot be used as the roadmap.
- **What may not go into the file.** No secrets, customer data or internal
  hosts; in a public repo no machine paths, account names or other projects;
  and never an unfixed vulnerability in exploitable detail. Such a row says
  "details given to the owner privately", and a Critical or High one left
  unfixed stops the cycle before the push until the owner decides.

### Changed
- `KNOWN_ISSUES.md`: row KI-019 (the skill did not do this for other projects)
  is fixed and replaced by a narrower one: the other workflow skills still do
  not write the file.
- One existing lock test now closes its cycle with `finish --nothing-open`,
  because a plain `finish` needs the file. Lock tests: 26 → 29.
- `KNOWN_ISSUES.md`: four rows added from the v5.1.0 reviews (KI-021 to
  KI-024).

### Files
`skills/release-cycle/SKILL.md`, `skills/release-cycle/scripts/scope.mjs`,
`skills/release-cycle/scripts/scope.test.mjs`, `KNOWN_ISSUES.md`, `CLAUDE.md`,
`SKILLS.md`, `README.md`, `docs/rules/release-process.md`,
`docs/rules/skills-integration.md`, `.claude-plugin/plugin.json`.

## [2026-12-26] - Deploy Hardening and Leftovers from v5.0.0 (v5.0.1)

No change to the agents or to what the skills do. This release closes what the
v5.0.0 release reported as open.

### Fixed
- **A root deploy no longer writes into another account's home.** Run as root,
  `deploy_agents.sh` hands an install that belongs to another account to that
  account (`runuser`, `sudo`, or `setpriv` for a uid with no account), so a link
  or a crafted manifest planted there cannot reach a file outside it. The old
  run deleted a root-owned file through a linked `skills` directory; the test
  for it fails on the v5.0.0 script. Files end up owned by the account, so the
  `chown -R` afterwards is gone.
  - The owner is found on the path as typed and on every path its links lead
    through: a relative path, or a link of root's that leads into a user's
    home, is handed over too. An install of root's whose `agents`, `skills` or
    `backups` leads into another account's files is not deployed (exit 4).
  - That run gets a root-owned copy of the source it can read but not change, a
    clean environment (nothing exported in root's shell reaches it), `/` as its
    directory, its own session without root's terminal, and a 30-minute limit
    where `timeout` is installed.
    A proxy setting that holds a password is not passed on.
  - An install that cannot be handed over (no way to switch account, or below a
    directory of root's that other accounts can write to, such as a Windows
    drive seen from WSL) is not deployed. The other installs still are, and the
    run ends with exit code 4. The same goes for an install whose deploy fails
    (exit 1).
  - A repo cache that another account can reach is not used by root: the run
    clones into a private directory. With a `HOME` that another account
    controls (`sudo` that keeps the caller's `HOME`), root runs git and the
    other tools with its own home, so that account's `.gitconfig` is not read;
    the same goes for a `TMPDIR` of that kind.
- **Windows:** a manifest entry behind a linked folder is ignored, a link where
  a retired skill or agent was is removed as a link (a recursive delete emptied
  the folder it pointed to). An elevated run deploys only inside your own
  profile and skips any other install (exit 4): Windows has no hand-over, so
  run the script as that account, without elevation.
- **macOS / BSD tools:** the Bash deploy no longer uses `find -printf`, `stat -c`
  or `getent`. With them it copied files but recorded an empty manifest, or
  stopped under `sudo`.
- **Backup of a linked directory:** when `skills/` or `agents/` is itself a link,
  the backup now holds a copy of the content, not a copy of the link.
- **Manifests with Windows line endings** (a home deployed by both scripts) no
  longer make every entry look stale, which left retired files in place.
- **Overlap report:** a plugin that shares more than five names is reported in
  one line (33 lines for an old copy of this toolkit before). A project path
  with a comma is shown as it is. A plugin list that is not valid JSON is caught
  by a parser when `python3` or `node` is installed, not only by its shape.
  `python3` runs with `-I`, so a `json.py` in the current directory is not
  imported (a deploy may run as root).
- **`release-cycle` approval:** `approve scope: V5.0.0 - also, ...` approved the
  ID "V5.0.0 - also". An ID set off by ` - `, `:` or `(` is now approved and
  ends the list, unless the words after it refuse ("V-2 - not yet"); any other
  wording is kept whole, so a sentence about an ID ("V-2 rejected") approves
  nothing.
- **Model wording:** docs, badges and the deploy preflight said 5.5 while `opus`
  and `sonnet` resolve to Opus 5.6 and Sonnet 5.6 (released 2026-12-21).
  `sdk-compliance.md` has a section on what differs, taken from Anthropic's
  pages; the 5.5 sections are marked as not yet re-tested on 5.6. Suggested
  provider pins are now the 5.6 IDs.
- **Dead links:** six skills pointed at 18 reference files that never existed.
  They now name related skills.

### Added
- **`KNOWN_ISSUES.md`:** every open item or leftover a release or session does
  not fix gets a row there (20 rows to start with, from the v5.0.0 and v5.0.1
  reviews). `CLAUDE.md` points to it, and the release checklist reads it when a
  release is planned (step 0) and updates it when one closes (step 11).
- `--claude-dir` can be repeated (PowerShell: `-ClaudeDirOverride 'dir1','dir2'`
  through `-Command`) to deploy to several installs in one run; the overlap
  total covers all of them. `--all-homes` and `--claude-dir` together are
  refused.
- `scripts/test-deploy.sh` (105 → 204 checks) and `scripts/test-deploy.ps1`
  (147 checks): tools without the GNU options, another account's install and
  what reaches it, linked directories, mixed line endings, several installs in
  one run, the collapsed report.
  `NOE_TEST_REPO` points the Bash tests at another checkout.

### Not covered
- No run on a real Mac: the portability fix is tested with tools that refuse the
  GNU options, and on Bash 3.2 in a container.
- Windows has no hand-over to the owning account: an elevated run does not
  deploy outside its own profile at all. That rule is tested with a
  switch that makes a normal run act as elevated, not from an elevated session
  with a second account.
- The hand-over leaves root's terminal through `setsid`, or `perl` where there
  is no `setsid` (macOS). The `perl` path was checked by hand on Linux only.

## [2026-12-26] - Role Roster Retired: Coordinator, Workers, Two Gates (v5.0.0)

**Breaking.** The 74-role agent roster is gone. The role is now a line in the brief
of a built-in agent, the model is chosen per call, and the knowledge stays in the 35
skills. Moving from v4: [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md).

### Why
- 65 role files told the agent to delegate, and none had the Agent tool. The
  orchestrator was told to "delegate only" with `tools: Read, Grep, Glob, Bash`.
- `backend-developer` and `frontend-developer` had no Write or Edit tool while being
  told to write code and to always update CLAUDE.md, PLAN.md and CHANGELOG.md.
- In five weeks of the maintainer's sessions (495 transcripts), 55 of the 74 roles
  were never invoked; two thirds of all spawns went to the built-in
  `general-purpose` agent, and half of the roster's share went to `code-reviewer`
  and `cyber-sentinel`.
- `skills:` preloads injected the full skill text on every spawn: about 55 KB for
  `code-reviewer`, about 137 KB for `devops-engineer`.
- Claude Code documents no coordinator mode and has not deprecated agent files. This
  release is a judgment about what the files were buying, not a platform requirement.

### Removed
- 72 agent files and the 12 division directories under `agents/`. They remain at tag
  `v4.4.3`.
- Per-role thinking budgets, "Delegation Cues", and the rule that agents update
  CLAUDE.md, PLAN.md and CHANGELOG.md on their own.
- `skills:` preloads on the two remaining agents, including four names on
  `social-media-strategist` that never resolved to a skill in this repo.
- "Target Agents" lists of retired roles in 22 skills.

### Changed
- `agents/code-reviewer.md`, `agents/cyber-sentinel.md`: moved to the top of
  `agents/` and rewritten as report-only gates. `tools: Read, Grep, Glob, Bash,
  Skill`, `model: opus`, `memory: project`. They load `semgrep-sast`,
  `silent-failure-audit` and `security-audit` on demand. Same names, so existing
  project memory under `.claude/agent-memory/` carries over.
- The gates say plainly that `memory: project` gives them Write and Edit and that
  those are for the memory directory only. `pipeline-quality` no longer claims
  `code-reviewer` lacks those tools.
- `council-of-experts`: seats are **lenses** (one line of expertise in the brief of a
  `general-purpose` agent) instead of roster agents. `panels.md` carries the panels
  and a 35-line lens catalogue. The gate seats are still `code-reviewer` and
  `cyber-sentinel`. A model named by the user or the calling skill wins.
- `scripts/deploy_agents.sh`, `scripts/deploy_agents.ps1`: validation checks for the
  two gate agents instead of the orchestrator file and a 25-agent floor. It warns on
  leftover v4 division directories (they are not the deploy's to delete) and fails
  when a gate name is defined by more than one file, since Claude Code may then load
  the old definition. The first v5 deploy removes the retired files it installed
  earlier (manifest-scoped, backed up under `~/.claude/backups`).
- `scripts/deploy_agents.sh`: the agent count no longer aborts the script under
  `set -e` when the install has no agent definitions.
- Anthropic's official skills are no longer copied by default. Claude provides them
  on most setups and a second copy lists each one twice. `--with-official-skills` /
  `-WithOfficialSkills` copies the missing ones and never overwrites.
- `scripts/verify-consolidation.sh`: `general-purpose` is a valid name in the checked
  docs, and `docs/archive/` counts as history like `CHANGELOG.md`.
- `pipeline-quality`: `code-reviewer` runs the review lens of Step 10 only. The
  invoking session runs the simplification lens and Step 11.
- Both gates rate findings outside the change, so a pre-existing Critical or High in
  touched code still reaches the zero-debt gate with a severity.
- `CLAUDE.md`, `README.md`, `SKILLS.md`, `CONTRIBUTING.md`, `MIGRATION_GUIDE.md`,
  `docs/rules/*`, `docs/CONTEXT_ENGINEERING.md`, both plugin manifests: rewritten for
  the new model.

### Added
- **Overlap check at the end of every deploy** (`scripts/deploy_agents.sh`,
  `scripts/deploy_agents.ps1`). It reports, per install: this repo also installed as
  the `noe` plugin (every skill and both agents listed twice); a skill, command or
  agent of the same name in another installed plugin, unless `settings.json` disables
  that plugin; plugins synced from a Claude account; your own
  `~/.claude/commands/<name>.md` named like a skill; and another skill directory that
  declares one of the deployed names. A plugin that `settings.json` does not
  enable is reported with the project it is installed for. Each name is reported
  once per plugin, and a plugin list that cannot be read is reported as not
  checked. It deletes nothing. `--strict` / `-Strict` exits with code 3 when it
  finds anything.
- A same-named skill or agent file that no earlier deploy installed is backed up
  under `~/.claude/backups` before it is replaced, and reported. A skill is replaced
  whole, so no file of the old copy stays behind. An identical copy is adopted
  without a warning. A link at one of those paths is replaced as a link, so nothing
  is written into what it points to.
- `scripts/test-deploy.sh`, `scripts/test-deploy.ps1`: the same cases on both
  platforms, run against throwaway Claude homes. They cover a fresh install, a
  repeat deploy, a forced refresh, the upgrade from a managed v4 install, v4 files
  without a manifest, a deploy that stopped halfway, the official skills, and
  every overlap above.
- `docs/rules/delegation.md`: coordinator, workers, gates, skills; how to brief a
  worker; model per call; when a new agent file is justified.
- `docs/archive/`: the v4 roster, selection guide, thinking policies, workflow doc,
  the August SDK compliance report, and changelog entries before v4.0.0.

### Fixed
- The agent manifest was written before the copy, so a first deploy that stopped
  halfway recorded your same-named agent file as its own and the next run replaced
  it without a backup. The manifest is now written only after the copy.
- `deploy_agents.ps1`: cloning the official skills aborted on Windows PowerShell 5.1
  as soon as git wrote its progress line.
- A manifest line is no longer trusted as a path. An entry that is absolute,
  contains `..`, or (in the Bash script) leads through a linked sub-directory is
  skipped and reported, in the stale purge and in `--force-wipe` / `-ForceWipe`.
  Before, such a line could delete a file outside the install.
- The official skills are cloned into a private temporary directory with an
  unpredictable name.
- The official-skills step cloned `anthropics/skills`, copied nothing because
  upstream moved its folders under `skills/`, and still printed "Anthropic skills
  installed". It now reads the current layout, says how many skills it copied, and
  warns when it copied none.

### Unchanged
- `skills/release-cycle/` is byte-for-byte identical to v4.4.3.
- All 35 skills ship; none was added or removed.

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

---

Entries before v4.0.0: [docs/archive/CHANGELOG-v1-v3.md](docs/archive/CHANGELOG-v1-v3.md).
