# Claude Code CLI Project Configuration - Nation of Elites

**Project:** Claude Code Agents - Team Nation of Elites
**Author:** Yassine Boumiza ([boumiza.com](https://boumiza.com))
**Repo:** [advisely/claude-code-agents-team-nation-of-elites](https://github.com/advisely/claude-code-agents-team-nation-of-elites)

## Mission

A skills-first toolkit for Claude Code: the main session coordinates, built-in agents do the work with a role stated in their brief, two gate agents review it, and 35 skills carry the knowledge — from concept to production, and from lead to revenue.

## Memory Layers

| Layer | File | Purpose |
|-------|------|---------|
| Identity & Voice | `CLAUDE.md` (this file) | Project identity, rule index — keep it a pointer file |
| Facts & Canon | `docs/rules/*.md` | Delegation rules, SDK rules, skill maps, release process |
| Working Notes | `CHANGELOG.md` | What shipped, release by release |
| Open Items | [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md) | Leftovers no release has fixed yet — read it when planning a release, update it when closing one |
| Refactor Map | [`REFACTOR.md`](REFACTOR.md) | Which blocks of code and which skills have been through simplify, review, security review, path tests and failure-handling checks, and when — read it when planning, update it when closing a release |
| History | `docs/archive/` | The v4 role roster and its rules — read on demand, not current |

## Rule Files (load on-demand)

| File | Domain | When Loaded |
|------|--------|-------------|
| [delegation.md](docs/rules/delegation.md) | Coordinator, workers, gates, skills; briefing; model per call | Always (project context) |
| [orchestration.md](docs/rules/orchestration.md) | Agent Teams, `/loop`, Cowork, official plugins, Opus/Sonnet steering | Orchestration & planning |
| [sdk-compliance.md](docs/rules/sdk-compliance.md) | Model aliases, breaking changes, server tools, provider pinning | SDK & API integration |
| [skills-integration.md](docs/rules/skills-integration.md) | Skills vs agents, workflow skills, surfaces | Skills usage |
| [standards.md](docs/rules/standards.md) | Agent frontmatter spec, doc standards, tool use | Agent development |
| [release-process.md](docs/rules/release-process.md) | Release checklist, deploy verification, lessons learned | Releasing & deploying |

## How Work Is Delegated

| Part | What it is |
|------|------------|
| Coordinator | The main session: plans, briefs, verifies, reports |
| Workers | Built-in `general-purpose` (build) and `Explore` (read-only sweeps), with a one-line role — a **lens** — in the brief |
| Gates | `code-reviewer` and `cyber-sentinel`: the only two agent files. Report-only, `opus`, project memory |
| Skills | Knowledge and procedures, loaded when the task needs them |

There are no divisions and no orchestrator agent. Add an agent file only when the work needs something a brief cannot set (tool restriction, memory, permission mode, hooks). Rules: [delegation.md](docs/rules/delegation.md).

## Model Policy

- **Aliases only, passed on the Agent call:** `haiku` for read-only sweeps (on `Explore`), `sonnet` for coding and well-scoped execution, `opus` for judgment, architecture and review. Never a version number.
- **The two gate agents are `opus`** in frontmatter. Nothing else sets a model in frontmatter.
- **No `effort:` frontmatter** without measured evidence.
- **Third-party providers don't move aliases** — pin `ANTHROPIC_DEFAULT_SONNET_MODEL` and `ANTHROPIC_DEFAULT_HAIKU_MODEL` (plus `ANTHROPIC_DEFAULT_OPUS_MODEL` on Foundry). The deploy scripts warn when unpinned.
- **Never ask an agent to print its reasoning** (`reasoning_extraction` refusals).

Details, breaking changes, and re-test criteria: [sdk-compliance.md](docs/rules/sdk-compliance.md). Steering: [orchestration.md](docs/rules/orchestration.md).

## Skills & Plugins

**35 custom skills** with 3-level progressive disclosure. Anthropic's official skills come with Claude; the deploy copies them only with `--with-official-skills`. `council-of-experts` is the standard way to convene a panel of expert lenses; `release-cycle` runs one release from the roadmap with a scope lock against drift, and does not close until what stays open is in `KNOWN_ISSUES.md`; `pipeline-quality` is the single pre-merge gate; `pipeline-full-build-cloud` / `-desktop` are standalone release chains. See [SKILLS.md](SKILLS.md) and [skills-integration.md](docs/rules/skills-integration.md); official plugin integrations are in [orchestration.md](docs/rules/orchestration.md).

## Surfaces

Runs in Claude Code (CLI / Desktop / IDE) and Claude Cowork. Skills (35) and slash commands also work in plain chat; the gate agents and hooks need Claude Code or Cowork. See [orchestration.md](docs/rules/orchestration.md) → *Claude Cowork*.

## Setup & Release

Install and usage: [README.md](README.md). Deploy locally with `bash scripts/deploy_agents.sh` (WSL/Linux/macOS) or `scripts/deploy_agents.ps1` (Windows); each deploy ends with an overlap check against plugins, commands and other skills (`--strict` fails on any), and a root deploy hands another account's install to that account. Release checklist and lessons learned: [release-process.md](docs/rules/release-process.md); the deploy and lock suites run locally before a release, and the `tests` workflow starts by hand only. Report a vulnerability privately: [SECURITY.md](SECURITY.md). **Every open item or leftover a session does not fix is recorded in [KNOWN_ISSUES.md](KNOWN_ISSUES.md)** before the session ends, and each new release takes rows from it. **What each block has been through is recorded in [REFACTOR.md](REFACTOR.md)**, not here: this file stays an index. Moving from v4: [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md).
