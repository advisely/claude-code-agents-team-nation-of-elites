# Migration Guide: Nation of Elites

## Migrating from v4 to v5

### What Changed

- **Removed:** the 74-role roster. 72 agent files were deleted, including the orchestrator.
- **Stays:** `code-reviewer` and `cyber-sentinel` (now report-only gates), the 35 skills, the plugin id `noe`, and the deploy scripts.

The role files could not delegate, implementer roles lacked Write/Edit, and most were never invoked. A role stated in the brief of a built-in agent does the same job. Read [delegation.md](docs/rules/delegation.md).

### Upgrade

```bash
git pull origin main
bash scripts/deploy_agents.sh     # Windows: scripts\deploy_agents.ps1
```

The first v5 deploy removes the retired role files that an earlier deploy installed in `~/.claude/agents` and backs them up under `~/.claude/backups`. Files copied there by hand are not tracked: delete them yourself.

Plugin users: the two agents are namespaced `noe:code-reviewer` and `noe:cyber-sentinel`.

Use one install method, not both. Each deploy ends with an overlap check that says so when the `noe` plugin is installed beside the copied files, and when another plugin, one of your commands or one of your skills shares a name with what was deployed. It reports and deletes nothing; `--strict` (`-Strict`) makes it exit with code 3.

The deploy no longer copies Anthropic's official skills (pdf, docx, ...): Claude provides them on most setups. Add `--with-official-skills` (`-WithOfficialSkills`) if yours does not. Copies an earlier deploy placed in `~/.claude/skills` are left alone.

### Same Result, New Way

Put the role in the brief of `general-purpose`, pass the model per call, and name the skill.

```text
v4:  Use the django-expert to add the invoices endpoint.
v5:  Use a general-purpose agent with model sonnet: "You work as a senior Django
     developer. Load django-patterns. Add the invoices endpoint in apps/billing/ only."
```

For small tasks, skip the delegation: the main session loads the skill and does the work.

| v4 roles | Use now |
|----------|---------|
| Framework and language experts | The matching `*-patterns` skill plus a Stack lens (a lens alone where no skill exists) |
| Architects, analysts, product and program roles, BD and content roles | A lens from [panels.md](skills/council-of-experts/panels.md); add `humanizer` for prose |
| QA, DevOps, SRE roles | `pipeline-quality` and the `pipeline-full-build-*` skills; a lens for one-off work |
| `code-reviewer`, `cyber-sentinel` | Unchanged names; memory preserved |
| `chief-operations-orchestrator` | The main session |

### Projects Whose CLAUDE.md Names Retired Roles

Replace each name with a lens line ("You work as ..."), or drop the routing table.

### Keeping a Role You Still Want

After deploying v5, restore the file from the v4.4.3 tag (or from the deploy backup) into `~/.claude/agents`:

```bash
git show v4.4.3:agents/<path> > ~/.claude/agents/<name>.md
```

Files you add yourself are never deleted by later deploys. A restored file may still point to other retired roles; edit those lines out.

---

## Earlier Migrations (v1 to v3)

History, kept for installs that are still on an old version. Upgrade straight to v5 with the steps above.

- **v1.x to v2.0:** the project became a Claude Code plugin. Natural-language requests replaced explicit `@agent-name` mentions as the recommended style. Install with `/plugin marketplace add advisely/claude-code-agents-team-nation-of-elites`, then `/plugin install noe@noe`.
- **v2.0 to v3.0:** Agent Skills were added, installed to `~/.claude/skills/` by the deploy script. No breaking changes. See [SKILLS.md](SKILLS.md).
- The SDK compliance report of that period is archived at [docs/archive/sdk-compliance-report-2026-08.md](docs/archive/sdk-compliance-report-2026-08.md).

## Getting Help

- [README.md](README.md) and [CLAUDE.md](CLAUDE.md)
- [GitHub Issues](https://github.com/advisely/claude-code-agents-team-nation-of-elites/issues) and [Discussions](https://github.com/advisely/claude-code-agents-team-nation-of-elites/discussions)
