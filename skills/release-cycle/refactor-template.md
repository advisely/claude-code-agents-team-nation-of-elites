# Refactor map

What each part of this codebase has been through, and where a pass is still owed.

| File | Holds | Never holds |
|------|-------|-------------|
| `CLAUDE.md` | Links to the two files below | Rows, findings, history |
| `KNOWN_ISSUES.md` | What is open: found and not fixed. The row goes when it is fixed | What was looked at |
| `REFACTOR.md` | What was looked at, when, and what is owed | A defect's description: the cell names its `KI` ID |

**Rules**

- A cell changes only from a proof the release cycle recorded, or another report or run you can point to. No proof, no **Full**.
- A new map starts with every cell at **None on record**. Nothing is filled in from memory.
- Name a block by its file and functions, never by line numbers: those go stale with the next change.
- When a block changes, its older **Full** cells get `changed since <version>`, unless the new pass covered the whole block again.
- No secrets, nothing private, and no detail of an unfixed vulnerability. A security issue whose details are withheld is not named on a block.
- Past about 50 KB, move each section to `docs/refactor/<section>.md` and keep the rules, a line per section and "Where a pass is owed" here.

**Reading a cell:** `<scope>, <date>, <version>`, for example `Full, 2026-01-31, v1.4.0; KI-012 open`.

| Scope | Meaning |
|-------|---------|
| **Full** | The whole block went through it |
| **Changed lines** | Only the lines a release changed went through it |
| **None on record** | Nothing shows it was done |
| n/a | Does not apply to this kind of code |

**Columns:** Risk is High when the block can lose data, cross an account boundary, handle a login or move money, otherwise Normal.
Tests are split into the expected path, the paths that go wrong, and the limits (empty, huge, twice, at once).
Mutation covers decision logic; it runs in a pass over this map or with a fix from `KNOWN_ISSUES.md`, not with every feature, so an open cell is the waiting list. Failure handling means a pass that looked for swallowed errors and false success.
Performance is for screens, APIs and jobs; elsewhere n/a.

Last update: **YYYY-MM-DD, vX.Y.Z**

## 1. <Section: one area of the app, such as Checkout>

A block is code that changes together: a module, a route group, a screen. Split a block into slices
(`Payment / refund`) only where the risk is High.

| Block | Risk | Simplify | Review | Security | Tests: happy | Tests: non-happy | Tests: edge | Mutation | Failure handling | Performance |
|-------|------|----------|--------|----------|--------------|------------------|-------------|----------|------------------|-------------|
| **Cart total** `src/cart.ts`: `total`, `applyDiscount` | High | None on record | None on record | None on record | None on record | None on record | None on record | None on record | None on record | n/a |

## Where a pass is owed

High risk first. A line names the block and the missing passes. It is not a task until the owner puts it on the
roadmap or approves it.

1. **Cart total**: every pass.
