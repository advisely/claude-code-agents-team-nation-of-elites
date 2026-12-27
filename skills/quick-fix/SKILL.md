---
name: quick-fix
description: Rapid bug fix workflow - diagnose, fix, test, and verify in one pass. Use for simple bugs that don't need full feature workflow.
---

# Quick Fix Workflow

Fast-track workflow for simple bug fixes.

## Process

For bug: `$ARGUMENTS`

### 1. Diagnose (30 seconds)
- Locate the bug using Grep/Glob
- Read the relevant code
- Identify root cause

### 2. Fix (implement immediately)
- Apply minimal fix
- Don't refactor unrelated code
- Preserve existing patterns

### 3. Test (verify fix)
- Run relevant tests
- Verify the bug is fixed
- Check for regressions

### 4. Output
```
## Quick Fix Complete

**Bug**: [Description]
**Root Cause**: [What was wrong]
**Fix**: [What was changed]
**File(s)**: [Modified files]
**Tests**: [Pass/Fail status]
```

## Record What Stays Open

Before the output above. Give every item this run noticed and did not fix a row in the project's `KNOWN_ISSUES.md` (create it if missing: ID, area, severity, issue, found in), and delete the rows it fixed. That covers review findings left open, checks that did not run, accepted risks and blocked work. The project's CLAUDE.md links to the file. Leave out secrets, and in a public repo machine paths, account names and other projects. Never write an unfixed vulnerability in exploitable detail: the row says "details given to the owner privately", and the owner gets the details in the report. If nothing stays open, say so in the report.

## When NOT to Use
- Complex bugs requiring architectural changes
- Bugs with unclear root cause
- Changes affecting multiple systems

For complex issues, use `/feature-workflow` instead.
