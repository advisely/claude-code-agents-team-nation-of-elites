# v5.4.1: the scope lock must not be silently off (KI-064)

**Status:** the owner put this into v5.4.1 on 2026-12-28, together with KI-062, and asked
for all of it. Built on 2026-12-28 under `/release-cycle`.

## Why

Both hooks of `release-cycle` start with a bare `node`. When `node` is not on the PATH
that Claude Code started with, the hook command ends with "node: command not found"
(exit 127). Claude Code reads that as a hook error, not as a refusal, so nothing is
blocked. A real cycle on Windows ran about 2.5 hours that way: Node had been installed
after the window was opened. `status` and `lock` printed "HOOK NOT RUNNING" and went on,
and so did the session. Reproduced with the v5.3.0 hook command and a PATH without Node.

The owner's standing rule is that a quality step is never left out silently. A lock that
is off without anyone deciding so breaks that rule for every step at once.

## What changes

1. **The hook commands in `SKILL.md`.** When `node` is not found: the tool-call hook
   refuses the call with one plain line (Node is not on this window's PATH; install it and
   restart Claude Code); the prompt hook does not block the owner's message and tells the
   session that the lock is off and that it must stop and say so.
2. **`scope.mjs`.** `lock` refuses to start a cycle while the hook is not running. The
   "HOOK NOT RUNNING" message names both causes (the skill was not started with
   `/release-cycle`; Node is not on the PATH of this window) and what to do for each.
3. **Both deploy scripts** warn, without failing, when Node 18 or later is not on the
   PATH: `release-cycle` needs it before Claude Code starts.
4. **Docs.** Node is listed as a requirement of `release-cycle` in `README.md`,
   `SKILLS.md` and the skill text, with "restart Claude Code after installing it".
5. **Tests.** The exact hook commands from `SKILL.md` run with a PATH without Node and
   must refuse (tool calls) or warn (prompts); with Node they pass harmless input. `lock`
   with a silent hook is refused. Each new test fails on the v5.3.0 files.

## Settled while building (2026-12-28)

- **No shell wrapper.** Claude Code has a hook setting for this: `onFailure: block`
  (documented, needs Claude Code 2.1.295; the deploy scripts already ask for 2.1.354).
  The tool-call hook now carries it. Checked in Claude Code itself with the skill's own
  hook lines: without Node the command is refused and the message ends with
  "node: not found"; with Node it runs. It also covers every other way the hook can fail
  to start, in any shell. This replaces the wrapper of change 1.
- **The prompt hook stays as it was.** It must never block the owner's message, and a
  failed prompt hook does not. The first tool call is refused with the reason, and the
  skill text says what to do, so it does not add a warning of its own.
- **No trap.** `/clear` or a new session ends the refusals; the skill text says so.
- **`lock` and `start` refuse with a silent hook.** `prove`, `done`, `block`, `audit` and
  `finish` do not, so a cycle can always be closed.
- **Not every new test fails on v5.3.0.** The tests of the refusals do; others guard
  behaviour that had to stay (a cycle can still be closed, a wrong ID is still named).
- **`Agent` is guarded too**, so no new subagent starts while the hook cannot run. A
  message to a subagent that already runs is not guarded.
- **An elevated Windows deploy does not look for `node`.** It says so and names the version
  the lock needs. As root, the Bash script starts it only when no other
  account can change it. A root run judges root's PATH, not that of the install's owner.
- **The hook's mark is kept per repository, not per session.** Another session that used
  the lock in the same repository within the last minute counts as a running hook.

## Questions the design started with

- **No trap.** With Node missing, `unlock scope` cannot work, because the same hook reads
  it. The refusal must say how to get out (restart Claude Code; a new session is not under
  the lock), and the skill text must say how the owner ends a stuck cycle by hand.
- **Which shell runs the hook.** The wrapper must work where Claude Code runs hooks
  through Git Bash on Windows and through `sh`/`bash` elsewhere; test both.
- **`prove`, `done` and `finish` with a silent hook:** refuse, or warn as today. A refusal
  must not leave a cycle that cannot be closed.

## Done when

1. The five changes above are in, and their tests fail on v5.3.0 and pass on the change.
2. A cycle started in a window without Node cannot edit, commit, push, tag or deploy,
   and the owner is told why in one line.
3. The deploy suites and the lock suite pass on Linux and Windows; mutation covers the
   decision logic changed in `scope.mjs` and in both deploy scripts.
4. `KNOWN_ISSUES.md`: KI-064 deleted.

## Order in the cycle

KI-064 first, then KI-062: the `finish` check that KI-062 adds is worth nothing while
the lock can be off.

## Estimate

About two hours for this item, about five for the release with KI-062, deploys included.
