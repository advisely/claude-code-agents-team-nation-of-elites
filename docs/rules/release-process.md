# Release Process & Lessons Learned

Maintainer checklist for cutting a Nation of Elites release. This repo ships Markdown skills, two gate agents, two deploy scripts, and plugin manifests — there is no app build, container, or VPS target, so the app-oriented steps of `/pipeline-full-build-*` (Stryker, knip, Playwright, image builds, VPS deploy) record **NOT RUN / N/A**, never a pass.

## Checklist

0. **Known issues in** — read [KNOWN_ISSUES.md](../../KNOWN_ISSUES.md) before choosing the scope. Take the rows the release touches, and at least the High ones; say which rows are left and why.
1. **Branch** — `feat/vX.Y.Z-<topic>` or `fix/vX.Y.Z-<topic>` off `main`.
2. **Version** — bump `.claude-plugin/plugin.json` only; it is the single source of truth.
3. **Consistency** — `bash scripts/check-version-consistency.sh` must print `PASS` (README badges/footer, skill counts, both manifests, plugin name).
4. **Scripts** — `bash -n scripts/deploy_agents.sh`, `shellcheck scripts/deploy_agents.sh`, and a PowerShell parser check of `scripts/deploy_agents.ps1` (from WSL: `powershell.exe -NoProfile -NonInteractive -Command "[System.Management.Automation.Language.Parser]::ParseFile('<wslpath -w path>',[ref]$null,[ref]$e); $e"`). When a deploy script changed, run its tests on committed code: `bash scripts/test-deploy.sh`, and `scripts/test-deploy.ps1` through `powershell.exe` with `-Source` pointing at a clone Windows git can read (a bare clone under the Windows temp directory works; a WSL path does not).
5. **Agents** — `ls agents/` lists exactly `code-reviewer.md` and `cyber-sentinel.md`; both are `model: opus` with no `skills:` preload, no `effort:`, and no `model: haiku`. `bash scripts/verify-consolidation.sh` passes its AC3/AC3b reference checks.
6. **CHANGELOG** — dated entry listing every changed file (`git diff --stat main`).
7. **Merge** — `git merge --no-ff` into `main`, push.
8. **Tag + GitHub release** — `git tag -a vX.Y.Z` on the merge commit, `git push origin vX.Y.Z`, `gh release create vX.Y.Z --notes "$(cat <changelog section>)"` (a snap-installed `gh` cannot read `/tmp`, so pass notes inline or from `$HOME`). **A version is not released until the tag and release exist.**
9. **Deploy locally** — `bash scripts/deploy_agents.sh` (WSL/Linux/macOS) and `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts/deploy_agents.ps1` (Windows); then diff `agents/` against `~/.claude/agents/` on both sides (`diff -rq --strip-trailing-cr`, since the Windows clone uses `core.autocrlf=true`). Use `--all-homes` on WSL when both `/root/.claude` and the user's home have Claude history. Read the **Overlap Check** section of each deploy's output: fix what it reports, or name it in the release report.
10. **Smoke test the models, not the files** — on each platform run `claude -p --agent code-reviewer --max-turns 1 --output-format json "Reply with exactly: OK" < /dev/null` (and the same for `cyber-sentinel`) and read `modelUsage`. Expect the current `opus` model. Discard the first one or two runs after a deploy or `claude update`, then require three clean runs in a row.
11. **Known issues out** — before the release is closed, and before any session ends with work left open, record in `KNOWN_ISSUES.md` every item that was noticed and not fixed: review findings left open, checks that could not be run, risks accepted, work blocked. One row each, with an ID, area, severity and where it was found. Delete the rows this release fixed. Nothing private goes in that file (no machine paths, account names or other projects). A release report may not list an open item that has no row there. Under `/release-cycle` the lock checks it: `finish` refuses until `KNOWN_ISSUES.md` was changed in the cycle (`finish --nothing-open` when nothing stays open).

## Lessons Learned

| Release | What went wrong | Rule now |
|---------|-----------------|----------|
| v4.0.0–v4.0.1 | `marketplace.json` description drifted because nothing read it | Consistency script checks both manifests (step 3) |
| v4.0.1 | Deploy could delete user-authored agents | Deploy only removes paths listed in its own `~/.claude/.noe-manifest-*` |
| v4.1.1 | `Read-Host` crashed under `powershell -NonInteractive`; native stderr rendered as `ErrorRecord` noise | Gate prompts on `Test-Interactive`; call natives through `Invoke-Native` |
| v4.1.0–v4.1.1 | Merged and pushed but never tagged or released on GitHub | Step 8 is mandatory; backfilled in v4.2.0 |
| v4.2.0 | Model aliases move only on a new enough Claude Code, and never on Bedrock/Vertex/Foundry/Claude Platform on AWS — an old install silently runs older models | Deploy scripts warn on Claude Code < 2.1.284 and on unpinned third-party providers |
| v4.2.0 | Parallel doc edits by several agents: a late message reached an agent after it finished; wording drifted between files | Give each agent disjoint file ownership; the lead fills cross-file placeholders; a final reviewer checks facts against one shared brief |
| v4.2.0 | Windows Claude Code was 2.1.282 while WSL was 2.1.284 — the moved agents would have run on Sonnet 5 on Windows | The deploy preflight flags it per platform; run `claude update` on **every** platform before the smoke test |
| v4.2.0 | The first headless sessions after deploy/update loaded a random subset of agents (`--agent ... not found`) and once served the previous Sonnet; repeated runs were clean | Treat the first runs after a deploy or update as warm-up; judge only on repeated runs (step 10) |
| v4.2.0 | `gh release create --notes-file /tmp/...` failed under snap confinement | Pass release notes inline (step 8) |
| v4.2.0 | A steering line told agents to "use the search tool" when their `tools:` had none | Condition tool-dependent steering on availability, or add the tool deliberately |
| v5.0.0 | 65 role files told the agent to delegate while none had the Agent tool; the implementer roles had no Write/Edit; 55 of 74 roles were never invoked in five weeks of sessions | A role is a line in the brief of a built-in agent. An agent file must set something a brief cannot, and its instructions must match its `tools:` |
| v5.0.0 | `memory: project` silently adds Write and Edit to an agent whose `tools:` omits them, so a "read-only" reviewer could edit | Say in the agent body that Write/Edit are for the memory directory only, and never describe such an agent as lacking those tools |
| v5.0.0 | The deploy cloned Anthropic's skills repo, copied nothing because upstream had moved its folders, and printed "installed". A copy that did land duplicated skills Claude already provides, and nothing noticed the `noe` plugin installed beside the copied files | A step reports what it copied, not that it ran. Official skills are opt-in. Every deploy ends with an overlap check, covered by `scripts/test-deploy.sh` and `.ps1` |
| v5.0.1 | A new regression test for a planted link passed on the old script too: this machine's rsync refuses links owned by another account, so the hole never opened | Run every new regression test against the previous release's script (`DEPLOY_SCRIPT=<old> bash scripts/test-deploy.sh`) and rework any that pass |
| v5.0.1 | A deploy run as root followed a link in another account's home and deleted a root-owned file | Root never writes into a home it does not own: the deploy runs as that account. A static check of the path is not enough, the account can swap it during the run |
| v5.0.1 | The first hand-over to the owning account still passed on root's environment, directory and terminal, and let the account own the script it ran; an independent review found it | Code that drops privileges starts clean: `env -i` with a short list, `cd /`, a new session, and code the lower account can read but not change. Have a reviewer who did not write it check every privilege change |

## Model-Release Alignment Pattern

When Anthropic ships a model: research from official docs first (write a dated brief), update [sdk-compliance.md](sdk-compliance.md) / [standards.md](standards.md) / [delegation.md](delegation.md) / [orchestration.md](orchestration.md), keep the two gate agents on aliases, keep CLAUDE.md to a pointer, and bump the minor version. A new model can enter **per invocation** before it enters any frontmatter (Haiku 5.5 in v4.3.0); a frontmatter move needs the re-test data in sdk-compliance.md first.
