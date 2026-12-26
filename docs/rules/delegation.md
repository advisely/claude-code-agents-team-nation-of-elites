# Delegation: Coordinator, Workers, Gates, Skills

v5.0.0 retired the 74-role roster. The role is now a line in the brief, not a file on disk.

## The Four Parts

| Part | What it is | Where it lives |
|------|------------|----------------|
| **Coordinator** | The main session. It plans, briefs, verifies, and reports to the user | The conversation |
| **Workers** | Built-in agents given a role in the brief: `general-purpose` to build, `Explore` for read-only sweeps | Claude Code built-ins |
| **Gates** | `code-reviewer` and `cyber-sentinel`: independent, report-only, with project memory | `agents/` (the only two files) |
| **Skills** | Knowledge and procedures, loaded when the task needs them | `skills/` (35) |

There are no divisions, no orchestrator agent, and no per-role thinking budgets.

## Briefing a Worker

A worker knows only what the brief says. Put in it:

1. **Lens.** One line: the expertise and what it must check or build. "You work as a senior Django developer: follow the patterns in the existing apps." Lens lines for reviews are in [panels.md](../../skills/council-of-experts/panels.md)
2. **Goal and done-criteria.** What must be true at the end
3. **Scope.** The files it owns, and "Change nothing else. Report other problems instead of fixing them."
4. **Skills to load,** by name, when one applies (`django-patterns`, `security-audit`)
5. **What you already ruled out,** so it does not repeat the search
6. **Report shape.** Short, with file paths and what was not verified

Give workers that write **disjoint files**. Verification stays with the coordinator: read the diff, do not take the report on trust.

## Model Per Call

Pass the alias on the Agent call. Never pass a version number.

| Alias | Work |
|-------|------|
| `haiku` | Read-only sweeps, digests, bulk extraction. Use `Explore`: a `haiku` override on `general-purpose` does not remove its Write/Edit tools |
| `sonnet` | Coding and well-scoped execution |
| `opus` | Judgment, architecture, review, and bugs `sonnet` failed to fix |

The gate agents carry `opus` in their frontmatter; pass no model for them. Set no `effort:` without measured evidence. Details: [sdk-compliance.md](sdk-compliance.md).

## Fan-Out

- One worker beats several. Delegate only independent, sizeable tracks
- **At most 2 workers in parallel**, launched in one message. Read-only sweeps may run beside a heavy worker
- Never delegate verification, and never ask a worker to print its reasoning

## The Two Gates

| Agent | Use | Frontmatter |
|-------|-----|-------------|
| `code-reviewer` | Severity-rated review of a diff before merge | `opus`, `memory: project`, no preloaded skills |
| `cyber-sentinel` | Security audit of a change, component or dependency set | `opus`, `memory: project`, no preloaded skills |

Both report and do not patch. `memory: project` gives them `Write` and `Edit`; their instructions limit those to the memory directory. Neither can spawn agents. Both load skills on demand through the `Skill` tool. `/pipeline-quality` and `/council-of-experts` dispatch them.

## When a New Agent File Is Justified

Only when the work needs something a brief cannot set: a tool restriction, `memory`, a `permissionMode`, `hooks`, or scoped `mcpServers`. Expertise alone is a lens or a skill. Format: [standards.md](standards.md).

## History

The v4 roster, its selection guide and its thinking budgets are in [docs/archive/](../archive/). The role files are at tag `v4.4.3`. Moving from v4: [MIGRATION_GUIDE.md](../../MIGRATION_GUIDE.md).
