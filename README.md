<div align="center">

# Claude Code Agents - Team Nation of Elites

<img src="assets/banner.jpg" alt="Nation of Elites: a skills-first toolkit for Claude Code. One session coordinates, built-in agents work from a brief, and two independent gates review before merge." width="820"/>

**A coordinator, briefed workers, two independent review gates and 35 skills for Claude Code.**

Take work from concept to production with skills loaded on demand and roles written into the brief.

[![Agents](https://img.shields.io/badge/agents-2-blueviolet?style=for-the-badge&logo=robot&logoColor=white)](docs/rules/delegation.md)
[![Skills](https://img.shields.io/badge/skills-35-green?style=for-the-badge&logo=bookopen&logoColor=white)](SKILLS.md)
[![License](https://img.shields.io/badge/license-MIT-orange?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE.md)
[![Version](https://img.shields.io/badge/version-5.4.2-red?style=for-the-badge&logo=semanticrelease&logoColor=white)](CHANGELOG.md)
[![Models](https://img.shields.io/badge/models-opus_|_sonnet_|_haiku-D97757?style=for-the-badge&logo=anthropic&logoColor=white)](#models)
[![Tests](https://img.shields.io/github/actions/workflow/status/advisely/claude-code-agents-team-nation-of-elites/tests.yml?branch=main&style=for-the-badge&label=tests)](https://github.com/advisely/claude-code-agents-team-nation-of-elites/actions/workflows/tests.yml)

*Created by [Yassine Boumiza](https://boumiza.com)*

[Quick Start](#quick-start) | [How It Works](#how-it-works) | [What You Get](#what-you-get) | [Skills](#agent-skills-system) | [Docs](#documentation) | [Contributing](#contributing)

</div>

---

## The Problem & The Solution

A capable model still needs the right knowledge for the task, a clear brief when work is delegated, and a second pair of eyes before a merge.

**Nation of Elites provides those.** Skills carry framework and domain knowledge, a short delegation rule says how to brief built-in agents, and two report-only agents review code and security with project memory.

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

## What You Get

| | What it does |
|:---|:---|
| **Two gate agents** | `code-reviewer` gives a severity-rated review of a diff; `cyber-sentinel` audits a change, component or dependency set. Both report and do not patch, and both remember the project's conventions and past findings |
| **`pipeline-quality`** | The single pre-merge gate: lint, types, build, a four-part security gate, tests, a happy / non-happy / edge case matrix, dead code, dependency audit, then a simplify pass and a severity-rated review. It records **NOT RUN** for a check that never executed, and stops before git |
| **`release-cycle`** | One release from the roadmap to production under a scope lock. A hook refuses edits, commits, pushes, tags and deploys outside the locked items, and the lock makes every item name a result you can see and show it once on real data before any review, stops an item that stands still, and does not let a cycle finish until that result, tests, simplify, review and security each have recorded proof (and mutation, for fixes from `KNOWN_ISSUES.md` and passes over `REFACTOR.md`). Only your typed approval changes the scope or skips a step |
| **`council-of-experts`** | A panel of 3-5 expert lenses on a spec, fix, architecture or release plan: independent first opinions, one cross-critique round, a ranked verdict |
| **Full build pipelines** | `pipeline-full-build-cloud` (web/API on a VPS or container platform) and `pipeline-full-build-desktop` (installable desktop apps): backup, quality gate, build, release, deploy or publish, verification, rollback target |
| **Pattern skills** | Framework, language, infrastructure and domain knowledge (Django, React, Next.js, Go, Terraform, Kubernetes and more), loaded only when the task calls for them |
| **Deploy scripts** | Bash and PowerShell installers that touch only what they installed: never your projects, settings, commands, plugins or credentials. They back up what they remove and any same-named file they did not install, stop before overwriting a skill you edited, and end with an overlap check |
| **Two records in your project** | `release-cycle` keeps `KNOWN_ISSUES.md` (what is open) and `REFACTOR.md` (which blocks of the code have been through simplify, review, security review, tests and mutation, when, and where a pass is still owed). A cycle does not finish until both are up to date. The toolkit keeps the same two for itself: [KNOWN_ISSUES.md](KNOWN_ISSUES.md) and [REFACTOR.md](REFACTOR.md) |

---

## Quick Start

### Prerequisites

| Platform | Requirement |
|:---|:---|
| **Windows** | [Git for Windows](https://git-scm.com/downloads/win) |
| **Linux / WSL2** | `git`, `rsync` |
| **macOS** | `git`, `rsync`. The script keeps its macOS code, but macOS is not tested since v5.3.0 |

`release-cycle` also needs Node 18 or later, on the `PATH` that Claude Code starts with: after installing Node, restart Claude Code. Without it the skill refuses every edit and command instead of running unguarded (Claude Code 2.1.295 or later), and both deploy scripts warn. Nothing else needs Node.

### Step 1: Install Claude Code

Follow Anthropic's [setup guide](https://code.claude.com/docs/en/setup), then verify with `claude doctor`.

<details>
<summary><strong>The usual commands</strong></summary>

```bash
# Linux / macOS / WSL2
curl -fsSL https://claude.ai/install.sh | bash
```

```powershell
# Windows (PowerShell)
irm https://claude.ai/install.ps1 | iex
```

On Windows, Git for Windows is required. With a portable Git, set:

```powershell
$env:CLAUDE_CODE_GIT_BASH_PATH = "C:\Program Files\Git\bin\bash.exe"
```

</details>

### Step 2: Deploy the Toolkit

Pick **one** install method: the deploy script or the plugin. Installing both lists every skill twice.

#### Automated Deployment (Recommended)

<details open>
<summary><strong>Linux / WSL2 / macOS (Bash)</strong></summary>

```bash
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
bash scripts/deploy_agents.sh
```

The two gate agents are now in `~/.claude/agents/` and the skills in `~/.claude/skills/`.

**WSL2 note:** the path `~/.claude` appears in Windows Explorer as `\\wsl.localhost\Ubuntu\home\<USER>\.claude`.

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
powershell -ExecutionPolicy Bypass -File scripts\deploy_agents.ps1
```

The two gate agents are now in `%USERPROFILE%\.claude\agents\` and the skills in `%USERPROFILE%\.claude\skills\`.

</details>

**What a deploy leaves alone.** `~/.claude/projects` (memory and session transcripts), `settings.json`, `commands/`, `plugins/`, credentials and the Claude Code install itself are never touched. The deploy removes only paths listed in its own manifest. It backs up to `~/.claude/backups` what it removes, any same-named file it did not install, and a skill you edited when you choose to replace it. **The two agent files are the exception:** an edit you made to `code-reviewer.md` or `cyber-sentinel.md` is overwritten without a backup ([KNOWN_ISSUES.md](KNOWN_ISSUES.md), KI-054), so keep your own version under another file name.

**Every deploy ends with an overlap check.** It reports, and deletes nothing:

| It finds | What it tells you |
|:---|:---|
| This repo also installed as the `noe` plugin | Every skill and both agents are listed twice, and for which project. Keep one install method |
| Another installed plugin with a skill, command or agent of the same name, unless `settings.json` disables it | Which plugin, which name, and the project it is installed for |
| Your own `~/.claude/commands/<name>.md` named like a skill | `/name` is ambiguous |
| A same-named skill or agent file the deploy did not install | It was backed up to `~/.claude/backups` before being replaced. A link is replaced without touching what it points to |

A plugin that shares more than five names is reported in one line, since that usually means a second copy of this toolkit.

**Exit codes.**

| Code | Meaning | What to do |
|:---:|:---|:---|
| 0 | Deployed | Nothing |
| 1 | A wrong option, a missing dependency or a refused input; in PowerShell also a backup that could not be written for an install (the others are still deployed) | Read the message |
| 2 | The deployed files failed validation | Read the message; redeploy |
| 3 | `--strict` (`-Strict`) and the overlap check found something | Fix what it names, or run without `--strict` |
| 4 | An install was not deployed because it belongs to another account and could not be handed over | Run the script as that account |
| 5 | An install holds a skill edited on that machine and was left untouched | Choose `--keep-local-skills` or `--replace-local-skills` |

<details>
<summary><strong>More than one install, root, and elevated runs</strong></summary>

Repeat `--claude-dir <dir>` or use `--all-homes` to deploy to several installs in one run; the overlap total covers all of them. `--list-homes` shows every install found and when it was last used.

In PowerShell, pass the list through `-Command`, because `-File` hands it over as one string:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "& .\scripts\deploy_agents.ps1 -ClaudeDirOverride 'C:\a\.claude','D:\b\.claude'; exit $LASTEXITCODE"
```

The `exit` keeps the script's exit code.

Run as root on Linux, an install that belongs to another account is deployed *as that account* (`runuser`, `sudo` or `setpriv`), with a clean environment and without root's terminal, so root never writes into a home it does not own. An install that cannot be handed over, or that sits below a folder other accounts can write to (a Windows drive seen from WSL, for example), is not deployed; the others still are, and the run ends with exit code 4.

On Windows there is no hand-over: an elevated run deploys only inside your own profile. An install outside it that you name is skipped (exit code 4); with `-AllHomes` such installs are not looked at, and the run says so without changing its exit code. Run the script as that account, without elevation.

</details>

<details>
<summary><strong>Skills you edited yourself</strong></summary>

Before a deploy changes an install, it compares each installed skill that carries one of our names with the source, with every published version and with what the last deploy wrote there. A skill that matches none of them was edited on that machine. That install is then left untouched, the run names the skills and ends with exit code 5; other installs in the same run are still deployed.

Choose one:

- `--keep-local-skills` (`-KeepLocalSkills`) deploys everything else and leaves those skills as they are.
- `--replace-local-skills` (`-ReplaceLocalSkills`) backs them up and installs ours.

`--force-wipe` alone does not override the stop. A link or other special file inside a skill counts as an edit.

</details>

Test the scripts with `bash scripts/test-deploy.sh` or `scripts\test-deploy.ps1`; both use throwaway directories.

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
<summary><strong>Linux / WSL2 / macOS</strong></summary>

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

A manual copy has no backup, no overlap check and no stop for skills you edited.

### Step 3: Use It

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

## Models

The docs, skills and agents name models by alias only, so they need no edit when Anthropic ships a model. The coordinator passes the alias on each Agent call:

| Alias | Used for |
|:---|:---|
| `haiku` | Read-only sweeps, log and CI digests, bulk extraction. Per call only, on `Explore`; never for edits, review, security or architecture |
| `sonnet` | Coding and well-scoped execution |
| `opus` | Judgment, architecture and review. Both gate agents run on it |

Which model each alias resolves to, since which Claude Code release, and what changed with it is kept in one dated place: [docs/rules/sdk-compliance.md](docs/rules/sdk-compliance.md). The deploy scripts carry the matching minimum Claude Code version and pin hints.

**Third-party providers do not move the aliases.** On Bedrock, Vertex, Foundry and Claude Platform on AWS, pin `ANTHROPIC_DEFAULT_SONNET_MODEL` and `ANTHROPIC_DEFAULT_HAIKU_MODEL` (and `ANTHROPIC_DEFAULT_OPUS_MODEL` on Foundry). The deploy scripts warn when they are not pinned on Bedrock, Vertex or Foundry, and when Claude Code is too old for the current aliases.

---

## Where It Runs

| Surface | Skills | Gate agents and hooks |
|:---|:---:|:---:|
| Claude Code: CLI, Desktop, VS Code and JetBrains extensions | Yes | Yes |
| Claude Cowork | Yes | Yes |
| Claude Desktop and web chat | Yes | No |

| System | Status |
|:---|:---|
| Linux | Tested before each release, as an ordinary user and as root |
| WSL2 | Where the toolkit is developed and deployed at each release; not a CI runner |
| Windows | Tested before each release with Windows PowerShell 5.1 in an ordinary session; elevated runs and PowerShell 7 were last tested with v5.3.0 ([KNOWN_ISSUES.md](KNOWN_ISSUES.md), KI-069) |
| macOS | Not tested since v5.3.0 ([KNOWN_ISSUES.md](KNOWN_ISSUES.md), KI-030) |

Agents and skills are plain Markdown files, so they read the same on every system; only the deploy scripts differ.

The toolkit builds on Claude Code features rather than replacing them: background and nested subagents, worktree isolation, `/loop`, Agent Teams (experimental), dynamic workflows, MCP connectors and Anthropic's official plugins. How each one fits, and the limits to set: [docs/rules/orchestration.md](docs/rules/orchestration.md). The deploy script can also offer to set up official connector plugins (GitHub, GitLab, Slack, Atlassian, Linear, Figma, Sentry, Vercel, Firebase, Supabase, Notion, Asana) when run interactively.

---

## Agent Skills System

**35 custom skills** with progressive 3-level loading. Anthropic's official skills come with Claude on most setups, so the deploy copies them only when asked (`--with-official-skills` / `-WithOfficialSkills`).

### How Skills Work

| Aspect | Agents | Skills |
|:---|:---|:---|
| **What** | Report-only gates (2) | Knowledge and procedures |
| **Where** | `~/.claude/agents/` | `~/.claude/skills/` |
| **Loading** | Spawned for a review or audit | Name and description always; the body when the task matches; bundled files on demand |

### Skills Library

<details>
<summary><strong>Workflow (5 skills)</strong></summary>

| Skill | Purpose |
|:---|:---|
| release-cycle | One release from roadmap to production, with a scope lock that refuses off-roadmap work and enforces the quality steps |
| council-of-experts | A panel of 3-5 lenses: independent review, cross-critique, ranked verdict |
| feature-workflow | Plan, implement, test, edge cases, simplify, review, document |
| quick-fix | Diagnose, fix, test, report, for simple bugs |
| pr-ready | Quality checks, commit, push, pull request, optional release |

</details>

<details>
<summary><strong>Security & DevOps (8 skills)</strong></summary>

| Skill | Purpose |
|:---|:---|
| pipeline-quality | Universal quality gate — lint, types, build, 4-part security gate (reviewer hook, Semgrep, reasoning pass, gitleaks), tests, happy/non-happy/edge matrix, dead code, dep audit, simplify + severity-rated review. Stops before git |
| pipeline-full-build-cloud | Standalone release chain for web/API apps on a VPS or container platform — failsafe backup with remote DB dump, quality gate, container build with SBOM and CVE gate, staging validation against a restored production schema, deploy over SSH, production smoke, one-command rollback, app-scoped cleanup |
| pipeline-full-build-desktop | Standalone release chain for installable desktop apps — failsafe backup, quality gate, native module rebuilds against the Electron ABI, code signing and notarization, packaged-binary launch/offline/clean-VM validation, staged update-feed publish, telemetry gate, local cleanup |
| security-audit | OWASP Top 10 checklist |
| semgrep-sast | SAST scanning + MCP plugin |
| github-actions | CI/CD templates |
| kubernetes-deployment | K8s patterns, autoscaling |
| terraform-patterns | IaC modules, state mgmt |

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

<details>
<summary><strong>Quality, UI, Writing and Domains (7 skills)</strong></summary>

| Skill | Category |
|:---|:---|
| silent-failure-audit | Quality: status, health and detection code that reports what is not true |
| pytest-patterns | Testing |
| tailwind-patterns | UI/Styling |
| antd-patterns | UI/Styling |
| humanizer | Writing: removes AI writing patterns |
| financial-trading-patterns | Specialized domain |
| crypto-defi-patterns | Specialized domain |

</details>

<details>
<summary><strong>Official Anthropic Skills (optional copies, not counted above)</strong></summary>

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

For detailed skills documentation, see **[SKILLS.md](SKILLS.md)**.

---

## Documentation

| Document | Purpose |
|:---|:---|
| [README.md](README.md) | Quick start and overview (this file) |
| [SKILLS.md](SKILLS.md) | Every skill, how skills load, how to write one |
| [docs/rules/delegation.md](docs/rules/delegation.md) | Coordinator, workers, gates and skills; how to brief; model per call |
| [docs/rules/](docs/rules/) | The other rule files: orchestration, SDK and model notes, skills integration, agent format, release process |
| [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md) | Migrating from v4 to v5, and earlier upgrades |
| [CHANGELOG.md](CHANGELOG.md) | What shipped, release by release |
| [KNOWN_ISSUES.md](KNOWN_ISSUES.md) | What no release has fixed yet |
| [REFACTOR.md](REFACTOR.md) | Which blocks have been through which quality passes, and when |
| [SECURITY.md](SECURITY.md) | How to report a vulnerability privately |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Contribution guidelines |
| [CLAUDE.md](CLAUDE.md) | Project configuration and rule index for Claude Code sessions in this repo |
| [docs/CONTEXT_ENGINEERING.md](docs/CONTEXT_ENGINEERING.md) | Context management practices |

---

## Upgrading

<details>
<summary><strong>From any previous version</strong></summary>

```bash
cd claude-code-agents-team-nation-of-elites
git pull origin main
bash scripts/deploy_agents.sh     # Linux/WSL2/macOS
# or
powershell -ExecutionPolicy Bypass -File scripts\deploy_agents.ps1  # Windows
```

v5.0.0 is a breaking change: the role roster is gone. See [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md).

The first v5 deploy removes the retired role files that an earlier deploy installed in `~/.claude/agents` and backs them up under `~/.claude/backups`.

If you edited one of our skills on your machine, the deploy stops for that install and tells you (exit code 5, see [Skills you edited yourself](#step-2-deploy-the-toolkit)).

</details>

---

## Contributing

Contributions are welcome! See **[CONTRIBUTING.md](CONTRIBUTING.md)** for guidelines.

1. Fork the project
2. Create your feature branch (`git checkout -b feature/AmazingNewSkill`)
3. Follow the [Skills Development Guidelines](CONTRIBUTING.md#skills-development-guidelines)
4. Commit with [conventional commits](CONTRIBUTING.md#commit-messages)
5. Open a Pull Request

Found a vulnerability? Report it privately: [SECURITY.md](SECURITY.md).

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

**Nation of Elites v5.4.2** -- 2 Gate Agents | 35 Skills | Coordinator and Briefed Workers | Council of Experts | Release Cycle with a Scope Lock | Claude Code + Cowork

*[Yassine Boumiza](https://boumiza.com)*

</div>
