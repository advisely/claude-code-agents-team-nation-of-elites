# v5.4.1: a REFACTOR.md in every project (KI-062)

**Status:** approved by the owner on 2026-12-28, with enforcement level 2 (see *Approaches*). The owner then chose v5.4.1 as the release, together with KI-064 ([lock-without-node design](2026-12-28-lock-without-node-design.md)); there is no v5.4.0.
Built on 2026-12-28 under `/release-cycle`.

**Settled while building**

- `finish` asks for the map when the cycle changed a file of an item. A cycle in which every item was blocked and none of their files changed has nothing to map; a blocked item that did change files owes it.
- The map must have changed after the last such item was closed. Without that, the empty map a first cycle creates would already pass.
- An item that is only a pass, and finds nothing to fix, is proven by its updated rows when its paths name `REFACTOR.md`.
- `--nothing-open` does not lift it: that option is about open issues.
- The map is asked for last, because it is filled from the proofs. Writing it is always in scope (with `docs/refactor/*.md`, for a map that was split) and makes no proof stale.
- Mutation is owed only by an item with a row in `KNOWN_ISSUES.md` when the scope is locked, or a pass that names `REFACTOR.md` (the owner's decision while this was being released). The map's Mutation column is the waiting list.
- The map cannot be the roadmap. Every cycle may write it, so a cycle could otherwise add its own next task.
- `REFACTOR.md` needs no `--shared` entry, for the same reason.
- This repository's map has one more word, **Cases**: its older version kept a single "paths tested" column, which cannot be split into three without a new pass.

## Why

`release-cycle` keeps a `KNOWN_ISSUES.md` in the project it runs in, but nothing records
which parts of the code have been simplified, reviewed, security-reviewed and tested, or
when. The owner used v5.3.0 on a new repository and got no `REFACTOR.md`: the one in this
repository was written by hand. The owner wants the three files to work together so that
an app stays smooth, fast, light and free of defects, without one file repeating another.

## What the owner asked for (their words, 2026-12-28)

- `REFACTOR.md` is created in the root folder.
- It maps the codebase per functions, sections, blocks and slices.
- It records simplify, code review, security review and happy / non-happy / edge-case
  tests, with timestamp and release version.
- `CLAUDE.md` references it, so it does not clash with or duplicate `KNOWN_ISSUES.md`.
- "Add anything else that I didn't think of."

## One job per file

| File | Holds | Never holds |
|------|-------|-------------|
| `CLAUDE.md` | Pointers to the other two and the rules for using them | Rows, findings, history |
| `KNOWN_ISSUES.md` | What is open: found and not fixed. A row is deleted when fixed | What was looked at |
| `REFACTOR.md` | What each part has been through, and where a pass is owed | A defect's description: an owed cell names the `KI` id instead |

## The map

- **Sections** are the areas of the app. A section holds **blocks**: code that changes
  together (a module, a route group, a screen). A block row names its **functions**.
  A block is split into **slices** only where the risk is high: authentication, money,
  deletion, privileges.
- Blocks are named by file and function, never by line number (line ranges went stale
  after one release here: KI-060).
- Columns, one per quality step the lock already proves: Simplify, Review, Security,
  Tests happy / non-happy / edge, Mutation. Added (proposal): Failure handling, and
  Performance for apps with a user interface or an API.
- A cell reads `<scope>, <date>, <version>`, with scope one of **Full**, **Changed lines**,
  **None on record**, `n/a`. It is copied from the proof the lock recorded for that step,
  so it needs no new judgment and no step that was not run can appear as done.
- A **Risk** column (High = can lose data, cross an account boundary, move money).
- A pass is **stale** when the block changed after it. The cycle that changes a block
  marks its older Full cells "changed lines since".
- A section **Where a pass is owed**, ordered by risk. High-risk owed passes are offered
  to the next cycle the way High known issues are.
- A new map starts with every cell at **None on record**. Nothing is backfilled without proof.
- Size: one file up to about 50 KB; past that, one file per section under `docs/refactor/`
  with the root file as the index. Nothing private, no vulnerability detail.

## Approaches (enforcement)

1. **Skill text and a template only.** No code. A session can skip it, which is the
   failure the owner has already paid for once.
2. **Level 1 plus the lock: `finish` refuses until `REFACTOR.md` is a committed file whose
   content changed in the cycle.** Reuses the `KNOWN_ISSUES.md` check in `scope.mjs`.
   **Chosen by the owner.** Estimate: about three hours, deploys included.
3. **Level 2 plus a script that lists unmapped files and stale rows.** Strongest; about
   half a day. Proposed for v5.5.0, with a row in `KNOWN_ISSUES.md`.

## What v5.4.1 changes (level 2)

- `skills/release-cycle/refactor-template.md`: the template above.
- `skills/release-cycle/SKILL.md`: read the map when planning; create it in the first
  cycle from a read-only sweep (`Explore`, `haiku`); update the rows an item touched when
  the item closes, from its recorded proofs; only the coordinator writes it; add
  `REFACTOR.md` (and `CLAUDE.md` when it lacks the links) to `--shared`; refresh
  "Where a pass is owed" before `finish`.
- `skills/release-cycle/scripts/scope.mjs` and its tests: the `finish` check, and the
  rule that the lock always lets `REFACTOR.md` be written. To settle while building:
  what `finish` asks of a cycle in which every item was blocked.
- This repository's `REFACTOR.md` moves to the template (function names in place of line
  ranges, which closes KI-060).
- `README.md`, `SKILLS.md`, `CLAUDE.md`, `docs/rules/release-process.md`,
  `docs/rules/skills-integration.md`, `CHANGELOG.md`, `plugin.json` 5.4.1,
  `scripts/published-skills.txt`. `KNOWN_ISSUES.md`: KI-062 and KI-060 deleted.

## Done when

1. `skills/release-cycle/refactor-template.md` exists with the sections, columns and cell
   format above.
2. `SKILL.md` tells the session to read the map when planning, create it in the first
   cycle, update the rows an item touched from its recorded proofs, and refresh
   "Where a pass is owed" before `finish`; only the coordinator writes the map.
3. `finish` refuses while `REFACTOR.md` at the repository root is missing, is not a
   regular file, has uncommitted changes, or is unchanged since the lock; it passes once
   the file is committed with new content. The hook lets the file be written during a
   cycle. Each case has a test that fails without the change. The rule for a cycle in
   which every item was blocked is decided and tested.
4. This repository's `REFACTOR.md` follows the template and holds no line ranges.
5. `scripts/check-version-consistency.sh` prints `PASS`, `scripts/published-skills.txt`
   is regenerated, and the `tests` workflow is green on the pushed commit.
6. Every local deploy and smoke test is done before `finish`. The WSL deploy puts the new
   lock in charge of the rest of the cycle, so it will ask for `REFACTOR.md` too.

## Not in v5.4.1

- The checking script (level 3).
- The other workflow skills (`pipeline-quality`, `pr-ready`, `feature-workflow`,
  `quick-fix`) writing to the map. They may read it.
- Any change to the owner's own global rules file.

## Quality steps

All of them run, under the lock: tests with a failing-first proof, simplify, one review
and one security review over the whole release, mutation on the decision logic changed
in `scope.mjs`. A step that does not apply to a Markdown-only item needs the owner's
typed `approve skip:`.
