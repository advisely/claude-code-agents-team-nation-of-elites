---
name: release-cycle
description: Use when the owner starts a release session on any project, asks to work through the roadmap, ship the next release, or continue the previous release cycle.
argument-hint: "[roadmap items or priorities for this cycle]"
disable-model-invocation: true
allowed-tools:
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" lock *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" start *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" widen *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" prove *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" done *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" block *)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" status)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" audit)
  - Bash(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" finish)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" lock *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" start *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" widen *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" prove *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" done *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" block *)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" status)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" audit)
  - PowerShell(node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs" finish)
hooks:
  PreToolUse:
    - matcher: "Edit|Write|NotebookEdit|Bash|PowerShell|Monitor|Agent|Skill"
      hooks:
        - type: command
          onFailure: block
          command: >-
            node -e "const fs=require('fs'),os=require('os'),p=require('path');const roots=[process.env.CLAUDE_CONFIG_DIR||p.join(os.homedir(),'.claude'),process.env.CLAUDE_PLUGIN_ROOT||'.'];const f=roots.map(r=>p.join(r,'skills/release-cycle/scripts/scope.mjs')).find(x=>fs.existsSync(x));if(!f){console.error('release-cycle: its scope lock script was not found under '+roots.join(' or ')+'. Install the toolkit with its deploy script or as a plugin.');process.exit(1)}process.argv.splice(1,0,f);import(require('url').pathToFileURL(f).href)" hook
  UserPromptSubmit:
    - hooks:
        - type: command
          command: >-
            node -e "const fs=require('fs'),os=require('os'),p=require('path');const roots=[process.env.CLAUDE_CONFIG_DIR||p.join(os.homedir(),'.claude'),process.env.CLAUDE_PLUGIN_ROOT||'.'];const f=roots.map(r=>p.join(r,'skills/release-cycle/scripts/scope.mjs')).find(x=>fs.existsSync(x));if(!f){console.error('release-cycle: its scope lock script was not found under '+roots.join(' or ')+'. Install the toolkit with its deploy script or as a plugin.');process.exit(1)}process.argv.splice(1,0,f);import(require('url').pathToFileURL(f).href)" hook
---

# Release cycle

Run one release cycle for this project. The owner's priorities for this cycle: $ARGUMENTS

**Goal:** ship the next open roadmap items so each target user can find and use them, with no regression on anything QA has already reported. Progress is a result a person can see, not steps finished, files written or reviews passed.

The project's CLAUDE.md, release checklist and scripts win over this skill; tell the owner about any conflict. If a step does not apply, say so; the proven steps (section 2) are different, and only the owner can skip one. If a needed script or check is missing, report the gap.

## 1. Lock the scope before changing anything

`SCOPE` below means `node "${CLAUDE_SKILL_DIR}/scripts/scope.mjs"`, run inside the project repo. While this skill is active, a hook refuses file edits, commits, pushes, tags and deploys that fall outside the lock.

1. Run `SCOPE status`. If a scope is active, resume it. Do not start a new one. If it prints `HOOK NOT RUNNING`, stop and give the owner that message; `lock` and `start` refuse until the hook runs. If instead every edit and command is refused, the message says what is missing. For `node`, tell the owner to install Node 18 or later if it is missing, then restart Claude Code: a window keeps the PATH it started with. `/clear` or a new session also ends the refusals; `unlock scope` cannot work until the hook runs. Never get around a missing `node` by calling it through a full path.
2. Read the roadmap's open rows and the project's `KNOWN_ISSUES.md`, if it has one. A known issue enters the scope like any other item: as a roadmap row, or with the owner's `approve scope: <its ID>`; the file itself cannot be the roadmap. The lock reads only `KNOWN_ISSUES.md` at the repo root: if the project keeps such a list elsewhere, tell the owner. Tell the owner which known issues touch the items you lock, and which High ones are left out and why. Read `REFACTOR.md` too, if there is one: it maps what each block of the code has been through. Tell the owner which passes are owed on the High-risk blocks the items touch. Order: the owner's priorities above, then the project's own priority order. If it has none: unfinished work, QA defects, foundations and their fixes, then improvements. Close a milestone before opening another.
3. Lock them in that order:
   `SCOPE lock --roadmap <file> --item "ID=what ships" --result "ID=what a person sees when it works" --shared "CHANGELOG.md,package.json"`
   - Every item names one result, on one path, that can be shown on real data: "a wall sent from app A arrives in app B with the right type", not "tables for the apps". Work for several apps or paths is several items, the owner's first one first. An approved plan is no reason to build it all before one path works.
   - It accepts only open rows from the committed roadmap, and refuses done, frozen and deferred ones.
   - If the gate lacks an audit tool that applies (section 4), lock `AUDIT-TOOLS=which tools` as its own item. It needs no roadmap row.
   - Passing over an earlier open row needs `--skip "ID=reason"`.
   - `--shared` is for release files every item touches: changelog, version files, help and docs. Add `CLAUDE.md` when it does not yet link to both `KNOWN_ISSUES.md` and `REFACTOR.md`.
4. Send the owner the lock output, the result per item in one sentence they can check themselves, what is out of scope, and a rough ETA. Continue without waiting unless a decision is missing.
5. If the project has no `REFACTOR.md`, create it now from `${CLAUDE_SKILL_DIR}/refactor-template.md`: an `Explore` agent (`haiku`, read-only) lists the sections, the blocks with their files and functions, and the High-risk ones; you check the list against the code and write the file. Every cell starts at "None on record". Commit it.
   - If a `REFACTOR.md` or a `docs/refactor/` exists but is not this map (a plan, for example), change nothing in it and ask the owner: the lock lets every cycle write these files and does not count them as work.
   - In a public repo, tell the owner before the first push that the map shows which High-risk blocks have had no security review.

If nothing is open, have the council propose three ranked items, then stop. A proposal is not a locked item.

## 2. Work one item at a time

- `SCOPE start <ID> --paths "src/x.ts,src/feature/**"`: names the files the item needs. The next item starts only when this one is done or blocked.
- `SCOPE done <ID> --proof "..."` or `SCOPE block <ID> --why "..."`.
- `SCOPE widen <ID> --paths "..." --why "..."`: only when the item cannot show its result without that file, never for a review finding in code the item did not change. Three per item; each goes in the final report.
- A finished item's files close when it is done, and open again for the gate once every item is closed.
- `done` means built, reviewed, tested and merged. The roadmap says shipped only after the production check, or after the merge if the project has nothing to deploy.
- Put the locked item and its paths in every subagent brief, with this line: "Change nothing else. Report other problems instead of fixing them. Do not commit, push, tag or deploy." When it returns, run `SCOPE audit` and read its diff.

**One path first.** Build the shortest path to the result, run it once on real data (the real model, file or account, not a made-up one), and record it: `SCOPE prove <ID> result --proof "what ran on which data and what was seen"`. Until then the lock refuses review agents, review skills and the `simplify`, `review`, `security` and `mutation` proofs. Do not polish and do not start another app or path before it.

**Standing still.** The lock counts, and then stops you until the owner speaks:

- Rounds: three commits to the item's files (the first build and two fix rounds) from the start to the result, and three more from the result to the close. Commit once per round. After the third, edits are refused, commits are not.
- Reviews: two per item, one combined review and one recheck of its fixes. Put the item's ID in the reviewer's description. Once every item is closed, the gate has two of its own (`approve more: gate reviews`). Messaging a reviewer that already runs is a review too, even where the lock cannot see it.

When it stops you, tell the owner in a few lines: the result, whether it was shown, what is missing and what it has cost. Do not work around it with Bash edits, amended commits or a reviewer described as a builder. An item locked before v5.4.2 has no result and no such limits.

**Proofs.** These steps need recorded proof: `result`, `tests`, `simplify`, `review` and `security` for each item, `mutation` for some, and `gate` once for the cycle.

- `SCOPE prove <ID> <step> --proof "what ran and what it showed"`, and `SCOPE prove gate --proof "..."` once every item is done or blocked and the work is committed.
- `tests` also takes `--red "..."`: the regression test seen failing without the change, or for a new feature the new test seen failing before the code.
- Only the coordinator runs `prove`, `done` and `block`, from the main worktree, after reading what the subagent produced.
- Prove a step after the work exists. A later change makes `review`, `security` and `gate` stale for the changed files, so prove them again: for a small fix read the changed lines yourself and say so, without a new reviewer. The other steps only show "changed since". `NOT ON THIS BRANCH` in the status is not stale: look on the branch it names before you repeat anything.
- **Mutation tests run only when the owner asked to fix something from `KNOWN_ISSUES.md` or `REFACTOR.md`**: an item whose ID has a row in `KNOWN_ISSUES.md` when the scope is locked, or a pass that names `REFACTOR.md` in its `--paths`. For every other item do not run them, do not ask about them and add no known issue for them: `SCOPE status` says `mutation not needed`, and the Mutation cell in `REFACTOR.md` ("None on record" or "changed since") is the waiting list for a later pass.
- `done` needs every step the item owes. A blocked item needs them too, unless none of its files changed.
- After `done`, update the rows of the blocks the item changed in `REFACTOR.md`, from the proofs you recorded: scope, date, version, and the `KI` ID of anything left open. A pass over the diff is "Changed lines"; it is "Full" only when the diff holds the whole block. Only the coordinator writes this file; it is always in scope and makes no proof stale. The privacy rules of section 8 step 4 hold for it too, and a security row whose details are withheld is never named on a block: that would show where the weakness is.
- An item that is only a pass over existing code (a review that may find nothing) names `REFACTOR.md` in its `--paths`. If nothing needs a fix, update and commit the rows first: they are then the work its proofs cover.
- The lock cannot check that a proof is true. It stops a step being left out by drift, or after an honest "not run". It does not stop a deploy over SSH or compose, `make`, a deploy that CI starts on a push, or a bare `git push origin v1.2.3`.

**Anything else you notice goes under "Other work noticed" in the final report and gets a row in `KNOWN_ISSUES.md` at close (section 8). It stays unfixed.** That includes a bug in a nearby file, a TODO, a stale dependency, a cosmetic flaw, and a reviewer's finding outside the diff. The one exception: a defect this cycle's own lines caused, or one without whose fix the item's result cannot be shown. "It is a real bug" and "the docs promise it" are not exceptions.

Stage, commit, merge and push in separate commands, so the lock can check each step.

When the lock refuses something, the answer is to leave that work alone, not to find another route. Only the owner can change the scope, by sending `approve scope: <ID>` or `unlock scope`, skip a step, by sending `approve skip: <ID> <step>` (`gate` alone for the gate), or raise a limit once, by sending `approve more: <ID> files` (one more widening), `<ID> rounds` (three more) or `<ID> reviews` (one more). Each is the whole message; several are separated by commas.

An approval is read strictly, and the lock tells you how it read the message: repeat that reading to the owner, so a wrong one is caught at once. The sure form is one ID per comma, alone, on one line (`approve scope: V-1, V-2`); only the first line is read. Words after an ID and ` - `, `:` or `(` are the owner talking and end the list; the ID counts only when those words plainly go on (`V-2 - also ...`, `V-2 - yes`). The whole message is set aside, earlier IDs included, by a refusing or doubting word (`except`, `not`, `but`, `if`, ...), a question, a sentence about an ID, free text beside an ID, or a later part that begins by backing out (`V-2 - yes, but not yet`). A free-text title is approved only as that exact text; put it in double quotes when it holds a refusing word or stands beside an ID.

After a compaction, a long gap, or finishing an item, run `SCOPE status` before choosing the next step.

## 3. Models

Always the latest version of each model. Pass the alias on the Agent call, never a version number.

| Alias | Work |
|---|---|
| `haiku` | Mechanical work and surveys |
| `sonnet` | Coding |
| `opus` | Tactics, strategy, review, and bugs Sonnet failed to fix |
| `fable` | Council of experts only, for complex requirements or blockers. This overrides the council skill's own model guidance |

Before heavy work or a deploy, check for other sessions on this project or machine (`ListAgents`, running processes). Check subagent claims against the diff or output.

## 4. Build and verify, in this order

1. Build the one path to the item's result, show it on real data and prove `result` (section 2). Then complete it with happy, non-happy and edge-case tests. Prove each regression test fails without the fix.
2. Leave no new technical debt. Fix existing debt only in the lines the item changes; list the rest.
3. Update project docs, help and support pages, and AI chat content.
4. Run one combined review on the changed lines only: one agent that did not write them reports simplifications, defects and security findings in three parts, one part for each proof. Two reviewers on the same diff find the same things twice, and a skill that starts several (`simplify`, `code-review`) does not fit the limit. Fix what the item's own lines caused; the rest gets a row in `KNOWN_ISSUES.md`. Then one recheck of the fixes, not of the whole diff. Where the change touches sign-in, permissions, secrets, payments or deletion, use the second review for `cyber-sentinel` instead, and recheck the fixes yourself with tests. If agents are not allowed, review it yourself, report "no independent review", and ask the owner for `approve skip: <ID> review`.
5. Only for an item that owes `mutation` (section 2): run mutation tests on the changed decision logic, in a separate worktree.
6. Test UI changes in a real browser as each affected role, on phone, tablet and desktop, in every supported language. Recheck earlier QA findings on every screen touched.
7. Review PACKAGES.md, package.json and deployment scripts. Fix what this release made outdated.
8. Commit, merge, run `SCOPE audit`, then run the full gate once on the merged code. Change nothing while it runs.
9. Push, back up, record the rollback version, deploy, and check production by role with temporary accounts. Remove them, then tag and publish the release.

By starting this skill, the owner authorises commit, merge, push, deploy and tag for the locked items, once the gate is proven. The lock refuses a tag or a deploy until every step and the gate are proven or skipped by the owner.

**Audit tools.** The gate must run every tool that applies: knip and fast-check (JS/TS), gitleaks (always), Trivy (dependencies and images), shellcheck (shell scripts), hadolint (Dockerfiles), squawk (PostgreSQL migrations), axe (web UI). Use equivalents for other languages. Stryker, or the equivalent, is not part of the gate: it runs in step 5, for the items that owe it. If one is missing, install, pin and add it to the gate once, under the `AUDIT-TOOLS` item. A missing or skipped tool is a FAILURE. Do not run the same audit twice.

## 5. Clean up, locally and on the server

- Remove this project's junk, dangling images and cache older than 24h, and its stray workers. Use the project's cleanup script if it has one.
- Always keep the running image, the rollback image and the latest backup.
- Never run a machine-wide prune, or stop another project's or session's processes.

## 6. Stop and ask the owner if

- one of the proven steps the item owes cannot run or seems not to apply: ask for `approve skip: <ID> <step>`; never decide this yourself
- the same check fails after three fix attempts
- a destructive or irreversible data change is needed
- production fails its check: roll back first, then report
- a Critical or High security finding would ship unfixed: ask before the push in section 4 step 9, not at the close
- the work needs the owner's decision or goes beyond the locked items

Never weaken, skip or delete a test, baseline or gate to get a pass. Report any change to one.

## 7. Status

Update the board (or the roadmap row, if there is no board) before the first edit, at each stage change, and at the end. Tag every item: queued, in progress, blocked, pending or done. At the same moments, show two tables:

1. item | action | status | progress bar with % | ETA
2. model | subagent tokens | share of subagent tokens, plus the total

Every row in table 1 is a locked item. Write "unknown" rather than estimate.

## 8. Close

1. Make the roadmap, specs, changelog, board and other artifacts agree on version and status. Move finished or outdated content to an archive and link to it.
2. Record a lesson only if it is new and likely to recur. Prefer an automated check over a written rule.
3. If CLAUDE.md is over 15 KB or outdated, use claude-md-management to trim it and move detail into linked files.
4. Record what stays open in `KNOWN_ISSUES.md` at the repo root. Create the file if it is missing. The lock always lets you write it.
   - One row for each item the cycle noticed and did not fix: review findings left open, checks that could not be run, risks accepted, work blocked, other work noticed. Each row has an ID (`KI-001`, counting up), area, severity (High, Medium, Low), the issue, and where it was found.
   - Delete the rows this cycle fixed. The changelog keeps the history.
   - Leave out secrets, customer data and internal hosts. In a public repo, also leave out machine paths, account names and other projects.
   - Never write the input or the steps that exploit an unfixed vulnerability. In a public repo, or when you cannot confirm the repo is private, write only `| KI-0NN | Security | severity | details given to the owner privately |`, and give the owner the details in the final report. In a repo you have confirmed is private, the row may name the file and the weakness.
   - CLAUDE.md must link to this file and to `REFACTOR.md`, and hold none of their rows. If a link is missing, add one line (CLAUDE.md is a shared file for that, see section 1; if it was not locked, `SCOPE widen` an item with it and say why).
   - Commit and push the file before the next step. After `finish`, nothing can be committed.
5. Finish `REFACTOR.md`: blocks added or removed, "changed since" on older "Full" cells, the "Last update" line, and "Where a pass is owed", High risk first. Commit and push it.
6. Run `SCOPE finish`. It refuses while an item is open, a step or the gate is not proven or is stale (`--nothing-open` also while the owner skipped one), a change is out of scope, `KNOWN_ISSUES.md` is not a committed file whose content changed in this cycle, `REFACTOR.md` is not one, or has not changed since the last item that changed files was closed (`--nothing-open` does not lift that), or a file inside the scope has uncommitted or staged changes (one that was already changed when the scope was locked counts once the cycle changes it again): after `finish` nothing can be committed. If this cycle leaves nothing new open and no item is blocked, run `SCOPE finish --nothing-open` and say so in the report. To leave a file uncommitted on purpose, add `--leave-uncommitted` and list the files in the report. On a file of an item or a shared file, `--leave-uncommitted` also needs the owner's `approve skip: gate`, because the gate proof asks for committed files. Neither form is pre-approved, so the owner may be asked. After it, report and stop. Do not pick more work.

**Final report, per item:** what changed, who can use it and where, the proof (test, browser, production), and anything NOT verified. Then: fixes, rows passed over, widenings with their reasons, open risks, and other work noticed. Every open item in the report names its row in `KNOWN_ISSUES.md`.
