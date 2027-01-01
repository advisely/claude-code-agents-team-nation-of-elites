# Skills Integration

## Skills vs Agents

| Aspect | Agents | Skills |
|--------|--------|--------|
| **What ships** | Two gates: `code-reviewer`, `cyber-sentinel` | 35 skills |
| **Location** | `~/.claude/agents/` | `~/.claude/skills/` |
| **Purpose** | An independent, restricted context with its own memory | Knowledge and procedures any session or worker can load |
| **Loading** | Spawned for a review | Progressive disclosure (3 levels) |
| **Format** | Markdown with YAML frontmatter | `SKILL.md` with bundled resources |

**Key principle:** expertise lives in skills and in the brief, not in agent files. A worker briefed as a Django developer loads `django-patterns`; no Django agent exists. An agent file is justified only when the work needs something a brief cannot set. Rules: [delegation.md](delegation.md).

## Progressive Disclosure Architecture

1. **Level 1: Metadata** (Always loaded) - Skill name and description in system prompt
2. **Level 2: Core Instructions** (Loaded when relevant) - Full `SKILL.md` with procedures
3. **Level 3: Additional Resources** (On-demand) - Referenced files, scripts, templates

## Who Loads Which Skill

Nothing is preloaded. A skill enters context when the session or a worker invokes it.

| Loaded by | Skills |
|-----------|--------|
| The main session | Workflow skills (below), and any pattern skill the task calls for |
| A worker (`general-purpose`) | The skills its brief names, e.g. `react-patterns` with `typescript-patterns` |
| `code-reviewer` | `semgrep-sast`, `silent-failure-audit` when the brief asks for that pass |
| `cyber-sentinel` | `security-audit`, `semgrep-sast`, `silent-failure-audit` |
| Prose deliverables (proposals, books, posts) | `humanizer` |

## Workflow Skills

35 custom skills ship in `skills/`. The workflow skills run in the main session and direct the work rather than adding knowledge:

| Skill | Use |
|-------|-----|
| `feature-workflow` | 7-phase feature build with quality gates |
| `quick-fix` | 4-step diagnose, fix, test, output |
| `pr-ready` | Quality checks, commit, push, PR, optional release |
| `council-of-experts` | Standard way to convene a panel of experts: 3-5 lenses chosen by artifact type, each run as an independent agent, one cross-critique round, ranked verdict. Runs in the main session so the user can steer; an optional `haiku` pre-read gathers facts only, never a panel seat |
| `release-cycle` | One release from roadmap to production. A hook refuses edits, commits, pushes, tags, and deploys outside the roadmap items locked at the start; each item shows its result on real data before any review and stops when it stands still; and the cycle does not finish until what stays open is in `KNOWN_ISSUES.md` and what each changed block went through is in `REFACTOR.md`. Started only by the user; needs Node 18+ and git |

## Cross-Surface Availability

Skills are the **most portable** component of the plugin — they run everywhere plugins load, including plain chat where agents and hooks do not:

| Surface | Skills | Agents |
|---------|--------|--------|
| Claude Code (CLI / Desktop / IDE) | ✅ | ✅ |
| Claude Cowork | ✅ | ✅ |
| Claude Desktop & web chat | ✅ | ❌ greyed out |

This makes skills the right home for knowledge that must survive outside an agentic session. Two consequences:

- **Don't duplicate Cowork's built-ins.** Cowork ships `pdf`, `docx`, `pptx`, `xlsx`, and `canvas-design` skills that load automatically for those file types. Custom skills should carry judgment (`humanizer`, `pipeline-quality`, `silent-failure-audit`), not file-format mechanics.
- **Frontmatter parsing is now tolerant** (Claude Code 2.1.186+): `display-name`, `default-enabled`, `fallback`, and `metadata.*` accept kebab-case, snake_case, and camelCase, and a malformed `SKILL.md` loads with empty metadata instead of failing. Existing skills need no changes.

## Security Considerations

- **Risk**: Malicious skills could introduce vulnerabilities or exfiltrate data
- **Mitigation**: Only install skills from trusted sources; audit contents before installation
- **Trusted Sources**: Official Anthropic (`github.com/anthropics/skills`), NoE custom skills (this repo)

For detailed skills documentation, see [SKILLS.md](../../SKILLS.md).
