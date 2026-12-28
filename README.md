<div align="center">

# Claude Code Agents - Team Nation of Elites

<img src="banner_v2.jpeg" alt="Nation of Elites Banner" width="600"/>

**A coordinator, briefed workers, two independent review gates and 35 skills for Claude Code.**

Take work from concept to production with skills loaded on demand and roles written into the brief.

[![Agents](https://img.shields.io/badge/agents-2-blueviolet?style=for-the-badge&logo=robot&logoColor=white)](docs/rules/delegation.md)
[![Skills](https://img.shields.io/badge/skills-35-green?style=for-the-badge&logo=bookopen&logoColor=white)](SKILLS.md)
[![License](https://img.shields.io/badge/license-MIT-orange?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE.md)
[![Version](https://img.shields.io/badge/version-5.3.0-red?style=for-the-badge&logo=semanticrelease&logoColor=white)](CHANGELOG.md)
[![Opus](https://img.shields.io/badge/Claude_Opus-5.6-9B59B6?style=for-the-badge&logo=anthropic&logoColor=white)](https://platform.claude.com/docs/en/models/opus-5-6/overview)
[![Sonnet](https://img.shields.io/badge/Claude_Sonnet-5.6-D97757?style=for-the-badge&logo=anthropic&logoColor=white)](https://platform.claude.com/docs/en/models/sonnet-5-6/overview)
[![Haiku](https://img.shields.io/badge/Claude_Haiku-5.5-2E86C1?style=for-the-badge&logo=anthropic&logoColor=white)](https://www.anthropic.com/claude-haiku-5-5)

*Created by [Yassine Boumiza](https://boumiza.com)*

[Quick Start](#quick-start) | [How It Works](#how-it-works) | [Skills](#agent-skills-system) | [Docs](#documentation) | [Contributing](#contributing)

</div>

---

## The Problem & The Solution

A capable model still needs the right knowledge for the task, a clear brief when work is delegated, and a second pair of eyes before a merge.

**Nation of Elites provides those.** Skills carry framework and domain knowledge, a short delegation rule says how to brief built-in agents, and two report-only agents review code and security with project memory.

---

## Platform Compatibility

Agents are platform-independent `.md` files -- they work identically on **Windows**, **Linux**, **macOS**, and **WSL2**.

| Interface | Supported | Config Path |
|:---|:---:|:---|
| Claude Code CLI (terminal) | Yes | `~/.claude/agents/` |
| VS Code + Claude Code extension | Yes | `~/.claude/agents/` |
| JetBrains + Claude Code extension | Yes | `~/.claude/agents/` |

---

## Quick Start

Get your AI workforce operational in under one minute.

### Prerequisites

| Platform | Requirement |
|:---|:---|
| **Windows** | [Git for Windows](https://git-scm.com/downloads/win) |
| **Linux / WSL2** | `git`, `rsync` |
| **macOS** | `git` (included with Xcode CLI tools). Not tested since v5.3.0 |

### Step 1: Install Claude Code

<details>
<summary><strong>Linux / macOS / WSL2</strong></summary>

```bash
# npm (if Node.js is installed)
npm install -g @anthropic-ai/claude-code

# Or use the official installer
curl -fsSL https://claude.ai/install.sh | sh
```

</details>

<details>
<summary><strong>Windows (native)</strong></summary>

```powershell
# PowerShell (recommended)
irm https://claude.ai/install.ps1 | iex

# Or via WinGet
winget install Anthropic.ClaudeCode
```

**Git for Windows is required.** If using a portable Git, set:

```powershell
$env:CLAUDE_CODE_GIT_BASH_PATH = "C:\Program Files\Git\bin\bash.exe"
```

</details>

Verify with `claude doctor`.

### Step 2: Deploy the Agents

#### Automated Deployment (Recommended)

<details>
<summary><strong>Linux / macOS / WSL2 (Bash)</strong></summary>

```bash
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
bash scripts/deploy_agents.sh
```

**Done!** The two gate agents are now in `~/.claude/agents/` and the skills in `~/.claude/skills/`.

**WSL2 note:** The path `~/.claude` appears in Windows Explorer as `\\wsl.localhost\Ubuntu\home\<USER>\.claude`.

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
powershell -ExecutionPolicy Bypass -File scripts\deploy_agents.ps1
```

**Done!** The two gate agents are now in `%USERPROFILE%\.claude\agents\` and the skills in `%USERPROFILE%\.claude\skills\`.

</details>

**Every deploy ends with an overlap check.** It reports, and deletes nothing:

| It finds | What it tells you |
|:---|:---|
| This repo also installed as the `noe` plugin | Every skill and both agents are listed twice, and for which project. Keep one install method |
| Another installed plugin with a skill, command or agent of the same name, unless `settings.json` disables it | Which plugin, which name, and the project it is installed for |
| Your own `~/.claude/commands/<name>.md` named like a skill | `/name` is ambiguous |
| A same-named skill or agent file the deploy did not install | It was backed up to `~/.claude/backups` before being replaced. A link is replaced without touching what it points to |

A plugin that shares more than five names is reported in one line, since that usually means a second copy of this toolkit. Add `--strict` (`-Strict` on Windows) to exit with code 3 when anything is found. Test the scripts with `bash scripts/test-deploy.sh` or `scripts\test-deploy.ps1`; both use throwaway directories.

**More than one install.** Repeat `--claude-dir <dir>` or use `--all-homes` to deploy to several installs in one run; the overlap total covers all of them. In PowerShell, pass the list through `-Command`, because `-File` hands it over as one string: `powershell -NoProfile -ExecutionPolicy Bypass -Command "& .\scripts\deploy_agents.ps1 -ClaudeDirOverride 'C:\a\.claude','D:\b\.claude'; exit $LASTEXITCODE"` (the `exit` keeps the script's exit code). Run as root on Linux or macOS, an install that belongs to another account is deployed *as that account* (`runuser`, `sudo` or `setpriv`), with a clean environment and without root's terminal, so root never writes into a home it does not own. An install that cannot be handed over, or that sits below a folder other accounts can write to (a Windows drive seen from WSL, for example), is not deployed; the others still are, and the run ends with exit code 4. On Windows there is no hand-over: an elevated run deploys only inside your own profile and skips any other install (exit code 4). Run the script as that account, without elevation.

**Skills you edited yourself.** Before a deploy changes an install, it compares each installed skill that carries one of our names with the source, with every published version and with what the last deploy wrote there. A skill that matches none of them was edited on that machine. That install is then left untouched, the run names the skills and ends with exit code 5; other installs in the same run are still deployed. Choose one: `--keep-local-skills` (`-KeepLocalSkills`) deploys everything else and leaves those skills as they are, or `--replace-local-skills` (`-ReplaceLocalSkills`) backs them up and installs ours. `--force-wipe` alone does not override the stop. A link or other special file inside a skill counts as an edit.

#### Plugin Installation (Alternative)

Nation of Elites is a third-party plugin, so you add its marketplace first, then install from it (two steps):

```bash
# 1. Register this repo as a marketplace
/plugin marketplace add advisely/claude-code-agents-team-nation-of-elites

# 2. Install the plugin from it
/plugin install noe@noe
```

The two gate agents become available as `noe:code-reviewer` and `noe:cyber-sentinel`, plus the 35 skills.

To hack on the plugin locally without installing, load it straight from a clone:

```bash
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
claude --plugin-dir ./claude-code-agents-team-nation-of-elites
```

#### Manual Installation

<details>
<summary><strong>Linux / macOS / WSL2</strong></summary>

```bash
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
mkdir -p ~/.claude/agents ~/.claude/skills
cp agents/*.md ~/.claude/agents/
cp -r skills/* ~/.claude/skills/
```

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.claude\agents", "$env:USERPROFILE\.claude\skills" | Out-Null
Copy-Item -Force agents\*.md "$env:USERPROFILE\.claude\agents\"
Copy-Item -Recurse -Force skills\* "$env:USERPROFILE\.claude\skills\"
```

</details>

### Using the Agents

The main session does the work, loads skills as needed, and calls a gate when you want an independent read.

```bash
cd my-project

# Run the full quality gate on the current diff
claude "/pipeline-quality"

# Convene a panel of lenses on a design before building it
claude "/council-of-experts audit docs/payment-spec.md"

# Run one release from the roadmap with a scope lock
claude "/release-cycle"

# Independent review: spawns code-reviewer
claude "review this diff"
```

---

## How It Works

| Part | What it is |
|:---|:---|
| **Coordinator** | The main session. It plans, briefs, verifies and reports to you |
| **Workers** | Built-in agents (`general-purpose` to build, `Explore` for read-only sweeps) given a role as a one-line lens in the brief, with the model alias passed per call |
| **Gates** | `code-reviewer` and `cyber-sentinel`: report-only agents with project memory |
| **Skills** | 35 custom skills, loaded on demand, carrying framework and domain knowledge |

A brief to a worker (`general-purpose`, `model: sonnet`):

```text
Lens: You work as a senior Django developer: follow the patterns in the existing apps.
Goal: POST /invoices validates input and returns 201; its tests pass.
Scope: apps/billing/ only. Report other problems instead of fixing them.
Skills: load django-patterns.
Ruled out: the URL routing is already correct.
Report: short, with file paths and what was not verified.
```

Full rules: [docs/rules/delegation.md](docs/rules/delegation.md).

**What happened to the 74 roles?** v5.0.0 retired them. The role files could not delegate, the implementer roles lacked Write/Edit, most were never invoked, and a role stated in the brief of a built-in agent does the same job without a file. See [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md) to move over, and [docs/archive/roster-v4.md](docs/archive/roster-v4.md) for the old list.

---

## Key Capabilities

### Claude Agent SDK Features

| Feature | Description |
|:---|:---|
| **[Claude Opus 5.6](https://platform.claude.com/docs/en/models/opus-5-6/overview)** | `opus` alias resolves to `claude-opus-5-6` (Claude Code v2.1.354+, Anthropic API; released 2026-12-21). Long-running agentic coding and knowledge work at $4/$20 per Mtok, 1M context, 128K output. Thinking always on, **default effort `medium`**, same thinking, effort and tool-choice settings as Opus 5.5. Both gate agents run on it |
| **[Claude Sonnet 5.6](https://platform.claude.com/docs/en/models/sonnet-5-6/overview)** | `sonnet` alias resolves to `claude-sonnet-5-6` (Claude Code v2.1.354+, Anthropic API; released 2026-12-21) — the default workhorse at $2/$10 per Mtok (Opus is exactly 2×), 1M context, 128K output, **default effort `medium`**. On Bedrock, Vertex, Foundry, and Claude Platform on AWS check what the alias resolves to and pin `ANTHROPIC_DEFAULT_SONNET_MODEL` |
| **[Claude Haiku 5.5](https://www.anthropic.com/claude-haiku-5-5)** | `haiku` alias resolves to `claude-haiku-5-5` (Claude Code v2.1.293+, Anthropic API) — **per-invocation only**, never in frontmatter (both shipped agents are `opus`). $0.10/$0.50 per Mtok at ≤100K-token prompts (20× cheaper than Sonnet), 1M context, 128K output, fastest Claude model at standard speed. The coordinator passes `model: haiku` for read-only sweeps, log/CI digests, bulk extraction or classification, and council pre-reads. Terminal-Bench 4.0 39.2% vs Sonnet 5.5's 70.6% at its launch, so never for edits, review, security, or architecture. Third-party providers: pin `ANTHROPIC_DEFAULT_HAIKU_MODEL` |
| **Subagent Coordination** | Parallel processing with isolated context windows; background by default, nested to depth 3. [delegation.md](docs/rules/delegation.md) allows at most 2 workers in parallel |
| **Dynamic Workflows** | Plan a task, then spin up parallel verified subagents in one session. Defaults to a medium size guideline (<15 agents) via `workflowSizeGuideline` |
| **Recurring Tasks (`/loop`)** | Session-level scheduler — repeat a prompt on a cadence (or self-paced), auto-expires after 7 days. |
| **Agent Teams** (experimental) | Multi-agent parallel work with shared task lists (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`) |
| **Mid-conversation system messages** | `role: "system"` after a user turn (no beta header) — preserves prompt cache on long agentic loops |
| **Task Budgets** (beta) | Advisory token countdown across a full agentic loop (`task-budgets-2026-03-13` beta header) |
| **Context Compaction** | Automatic summarization at 80% usage (47% token reduction) |
| **Persistent Memory** | Both gate agents retain project knowledge across sessions via `memory: project` |
| **MCP Integration** | External services (Slack, GitHub, Jira, Figma, Sentry) via Model Context Protocol |
| **Worktree Isolation** | Subagents work in isolated git worktrees for parallel development |
| **Official Plugins** | Auto-detection and setup of Anthropic official plugins (GitHub, Slack, Jira, etc.) |
| **Semgrep SAST** | Automated security scanning via CLI and MCP plugin integration |
| **Universal Pipelines** | Stack-adaptive quality gates and full build pipelines |
| **Claude Cowork** (research preview) | The 2 gate agents + 35 skills load in Cowork — Anthropic's agentic surface for non-technical knowledge work, now on web and mobile |

### Official Plugin Integrations

The deploy script auto-detects and offers to configure these official Anthropic plugins:

| Plugin | Category |
|:---|:---|
| **GitHub** | Development |
| **Slack** | Communication |
| **Jira** | Project Management |
| **Linear** | Project Management |
| **Figma** | Design |
| **Sentry** | Monitoring |
| **Vercel** | Deployment |
| **Firebase** | Backend |
| **Supabase** | Database |
| **Notion** | Documentation |
| **Confluence** | Documentation |
| **Asana** | Project Management |

---

## Agent Skills System

**35 custom skills** with progressive 3-level loading. Anthropic's official skills come with Claude on most setups, so the deploy copies them only when asked (`--with-official-skills` / `-WithOfficialSkills`).

### How Skills Work

| Aspect | Agents | Skills |
|:---|:---|:---|
| **What** | Report-only gates (2) | Training manuals & toolkits |
| **Where** | `~/.claude/agents/` | `~/.claude/skills/` |
| **Loading** | Spawned for a review or audit | Progressive disclosure |

### Skills Library

<details>
<summary><strong>Official Anthropic Skills (optional copies)</strong></summary>

| Skill | Purpose |
|:---|:---|
| pdf | PDF manipulation, forms, extraction |
| docx | Word document creation/editing |
| pptx | PowerPoint presentations |
| xlsx | Excel with formulas and charts |
| mcp-builder | MCP server development |
| webapp-testing | Playwright UI testing |
| skill-creator | Interactive skill development |
| web-artifacts-builder | React/Tailwind components |
| canvas-design | Visual art creation |

</details>

<details>
<summary><strong>Framework Patterns (8 skills)</strong></summary>

| Skill | Framework |
|:---|:---|
| django-patterns | Django ORM, DRF, auth |
| react-patterns | React hooks, performance |
| vue-patterns | Vue 3 Composition API, Pinia |
| nextjs-patterns | Next.js 14 App Router, RSC |
| rails-patterns | Ruby on Rails, ActiveRecord |
| java-patterns | Spring Boot, JPA, microservices |
| go-patterns | Concurrency, interfaces |
| laravel-patterns | Eloquent, API resources |

</details>

<details>
<summary><strong>Security & DevOps (8 skills)</strong></summary>

| Skill | Purpose |
|:---|:---|
| security-audit | OWASP Top 10 checklist |
| semgrep-sast | SAST scanning + MCP plugin |
| pipeline-quality | Universal quality gate — lint, types, build, 4-part security gate (reviewer hook, Semgrep, reasoning pass, gitleaks), tests, happy/non-happy/edge matrix, dead code, dep audit, simplify + severity-rated review. Stops before git |
| pipeline-full-build-cloud | Standalone release chain for web/API apps on a VPS or container platform — failsafe backup with remote DB dump, quality gate, container build with SBOM and CVE gate, staging validation against a restored production schema, deploy over SSH, production smoke, one-command rollback, app-scoped cleanup |
| pipeline-full-build-desktop | Standalone release chain for installable desktop apps — failsafe backup, quality gate, native module rebuilds against the Electron ABI, code signing and notarization, packaged-binary launch/offline/clean-VM validation, staged update-feed publish, telemetry gate, local cleanup |
| github-actions | CI/CD templates |
| kubernetes-deployment | K8s patterns, autoscaling |
| terraform-patterns | IaC modules, state mgmt |

</details>

<details>
<summary><strong>More Skills (11)</strong></summary>

| Skill | Category |
|:---|:---|
| humanizer | Writing Quality (removes AI writing patterns) |
| tailwind-patterns | UI/Styling |
| antd-patterns | UI/Styling |
| financial-trading-patterns | Specialized Domain |
| crypto-defi-patterns | Specialized Domain |
| pytest-patterns | Testing |
| silent-failure-audit | Quality Assurance |
| feature-workflow | Workflow Automation |
| quick-fix | Workflow Automation |
| pr-ready | Workflow Automation |
| council-of-experts | Workflow Automation (convene a panel of 3–5 lenses: independent review, cross-critique, ranked verdict) |
| release-cycle | Workflow Automation (one release from roadmap to production, with a scope lock that refuses off-roadmap work) |

</details>

<details>
<summary><strong>Core Language Patterns (7 skills)</strong></summary>

| Skill | Focus |
|:---|:---|
| nodejs-patterns | Async, streams, worker threads |
| python-patterns | Type hints, async, dataclasses |
| fastapi-patterns | DI, async DB, auth |
| express-patterns | Middleware, error handling |
| typescript-patterns | Advanced types, generics |
| vite-patterns | Build config, plugins |
| zustand-patterns | State management, slices |

</details>

For detailed skills documentation, see **[SKILLS.md](SKILLS.md)**.

---

## Documentation

| Document | Purpose |
|:---|:---|
| [README.md](README.md) | Quick start and overview (this file) |
| [CLAUDE.md](CLAUDE.md) | Project configuration and rule index |
| [SKILLS.md](SKILLS.md) | Agent Skills system documentation |
| [CHANGELOG.md](CHANGELOG.md) | Version history and release notes |
| [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md) | Migrating from v4 to v5, and earlier upgrades |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Community contribution guidelines |
| [docs/CONTEXT_ENGINEERING.md](docs/CONTEXT_ENGINEERING.md) | Context management best practices |
| [docs/rules/delegation.md](docs/rules/delegation.md) | Coordinator, workers, gates and skills |
| [docs/rules/](docs/rules/) | Modular rule files (6 files) |

---

## Upgrading

<details>
<summary><strong>From any previous version</strong></summary>

```bash
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
bash scripts/deploy_agents.sh     # Linux/macOS/WSL2
# or
powershell -ExecutionPolicy Bypass -File scripts\deploy_agents.ps1  # Windows
```

v5.0.0 is a breaking change: the role roster is gone. See [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md).

The first v5 deploy removes the retired role files that an earlier deploy installed in `~/.claude/agents` and backs them up under `~/.claude/backups`.

</details>

---

## Contributing

Contributions are welcome! See **[CONTRIBUTING.md](CONTRIBUTING.md)** for guidelines.

1. Fork the project
2. Create your feature branch (`git checkout -b feature/AmazingNewSkill`)
3. Follow the [Skills Development Guidelines](CONTRIBUTING.md#skills-development-guidelines)
4. Commit with [conventional commits](CONTRIBUTING.md#commit-messages)
5. Open a Pull Request

---

## Credits & References

| | Resource |
|:---|:---|
| **Author** | [Yassine Boumiza](https://boumiza.com) -- [GitHub](https://github.com/advisely/) |
| **Repository** | [advisely/claude-code-agents-team-nation-of-elites](https://github.com/advisely/claude-code-agents-team-nation-of-elites) |
| **Anthropic Docs** | [Building Effective Agents](https://www.anthropic.com/engineering/building-effective-agents) |
| **Agent Skills** | [Equipping Agents for the Real World](https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills) |
| **Agent SDK** | [Building Agents with Claude Agent SDK](https://www.anthropic.com/engineering/building-agents-with-the-claude-agent-sdk) |
| **Plugins** | [Claude Code Plugins Announcement](https://www.anthropic.com/news/claude-code-plugins) |
| **Agent Teams** | [Building a C Compiler with Agent Teams](https://www.anthropic.com/engineering/building-c-compiler) |
| **Construction AI** | [IMPARARIA](https://impararia.com) -- Progressive Deployment Methodology |

---

## License

Distributed under the **MIT License**. See [LICENSE.md](LICENSE.md) for details.

If you find this project useful:

- Star the repository
- Share with your team
- [Discuss](https://github.com/advisely/claude-code-agents-team-nation-of-elites/discussions) / [Report Issues](https://github.com/advisely/claude-code-agents-team-nation-of-elites/issues)

---

<div align="center">

**Nation of Elites v5.3.0** -- Claude Opus 5.6 + Sonnet 5.6 + Haiku 5.5 | 2 Agents | 35 Skills | Council of Experts | Claude Code + Cowork | Dynamic Workflows | /loop Recurring Tasks | Task Budgets | Adaptive Thinking | Official Plugins | Agent Teams | Semgrep SAST

*[Yassine Boumiza](https://boumiza.com)*

</div>
