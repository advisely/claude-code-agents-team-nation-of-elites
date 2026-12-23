<div align="center">

# Claude Code Agents - Team Nation of Elites

<img src="banner_v2.jpeg" alt="Nation of Elites Banner" width="600"/>

**An orchestrated AI workforce that functions like a real-world company.**

Supercharge your work with a complete, role-based AI team that takes projects from concept to production — and from lead to revenue.

[![Agents](https://img.shields.io/badge/agents-74-blueviolet?style=for-the-badge&logo=robot&logoColor=white)](agents/)
[![Divisions](https://img.shields.io/badge/divisions-12-blue?style=for-the-badge&logo=sitemap&logoColor=white)](docs/rules/organization.md)
[![Skills](https://img.shields.io/badge/skills-35-green?style=for-the-badge&logo=bookopen&logoColor=white)](SKILLS.md)
[![SDK](https://img.shields.io/badge/SDK_compliance-10%2F10-brightgreen?style=for-the-badge&logo=checkmarx&logoColor=white)](docs/SDK_COMPLIANCE_REPORT.md)
[![License](https://img.shields.io/badge/license-MIT-orange?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE.md)
[![Version](https://img.shields.io/badge/version-4.4.2-red?style=for-the-badge&logo=semanticrelease&logoColor=white)](CHANGELOG.md)
[![Opus](https://img.shields.io/badge/Claude_Opus-5.5-9B59B6?style=for-the-badge&logo=anthropic&logoColor=white)](https://www.anthropic.com/claude-opus-5-5)
[![Sonnet](https://img.shields.io/badge/Claude_Sonnet-5.5-D97757?style=for-the-badge&logo=anthropic&logoColor=white)](https://www.anthropic.com/claude-sonnet-5-5)
[![Haiku](https://img.shields.io/badge/Claude_Haiku-5.5-2E86C1?style=for-the-badge&logo=anthropic&logoColor=white)](https://www.anthropic.com/claude-haiku-5-5)

*Created by [Yassine Boumiza](https://boumiza.com)*

[Quick Start](#-quick-start) | [Agent Roster](#-complete-agent-roster-by-department) | [Skills](#-agent-skills-system) | [Docs](#-documentation) | [Contributing](#-contributing)

</div>

---

## The Problem & The Solution

A single, generalist AI, no matter how powerful, lacks the specialized expertise and structured workflow of a real-world company. Complex projects require a team of specialists -- architects, managers, developers, testers, and security experts -- all working in concert.

**The "Nation of Elites" is the solution.** It's not just a collection of agents; it's a fully-realized, virtual IT organization. Each agent has a specific role, a clear mission, and defined responsibilities, mirroring the structure of a high-performing tech company.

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
| **macOS** | `git` (included with Xcode CLI tools) |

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

**Done!** All 74 agents are now in `~/.claude/agents/` and ready to use.

**WSL2 note:** The path `~/.claude` appears in Windows Explorer as `\\wsl.localhost\Ubuntu\home\<USER>\.claude`.

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
powershell -ExecutionPolicy Bypass -File scripts\deploy_agents.ps1
```

**Done!** All 74 agents are now in `%USERPROFILE%\.claude\agents\` and ready to use.

</details>

#### Plugin Installation (Alternative)

Nation of Elites is a third-party plugin, so you add its marketplace first, then install from it (two steps):

```bash
# 1. Register this repo as a marketplace
/plugin marketplace add advisely/claude-code-agents-team-nation-of-elites

# 2. Install the plugin from it
/plugin install noe@noe
```

All 74 agents become available as scoped subagents (e.g. `noe:03_Engineering_Division:backend-developer`), plus the 35 skills.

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
mkdir -p ~/.claude && cp -r agents ~/.claude/agents
```

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
git clone https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.claude\agents" | Out-Null
Copy-Item -Recurse -Force agents\* "$env:USERPROFILE\.claude\agents\"
```

</details>

### Using the Agents

```bash
cd my-project

# Strategic planning - auto-spawns project-sponsor, program-manager, product-manager
claude "Initialize a new e-commerce project. Define goals, roadmap, and tech stack."

# Development - spawns chief-operations-orchestrator and specialists
claude "Build user authentication with React frontend and Django REST API backend"

# Code review - spawns code-reviewer with Semgrep SAST
claude "Review the payment integration code for security and best practices"

# Deployment - spawns devops-engineer and cloud-architect
claude "Setup production infrastructure with CI/CD pipeline on AWS"
```

---

## Complete Agent Roster by Department

<table>
<tr>
<td>

### Executive Office
| | Agent | Role |
|:---:|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/target/blueviolet"> | `project-sponsor` | Strategic vision, budget, ROI |
| <img width="16" src="https://cdn.simpleicons.org/trello/blueviolet"> | `program-manager` | Portfolio oversight, cross-project |

</td>
<td>

### Strategy & Planning
| | Agent | Role |
|:---:|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/blueprint/royalblue"> | `business-analyst` | Requirements, gap analysis (opus) |
| <img width="16" src="https://cdn.simpleicons.org/diagramsdotnet/royalblue"> | `functional-analyst` | Process modeling, specs (opus) |
| <img width="16" src="https://cdn.simpleicons.org/roadmapdotsh/royalblue"> | `product-manager` | Vision, roadmap, priorities (opus) |
| <img width="16" src="https://cdn.simpleicons.org/archlinux/royalblue"> | `solution-architect` | Tech architecture, stacks (opus) |
| <img width="16" src="https://cdn.simpleicons.org/figma/royalblue"> | `ux-ui-architect` | UX research, interfaces |

</td>
</tr>
</table>

<table>
<tr>
<td>

### Project Management
| | Agent | Role |
|:---:|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/jirasoftware/teal"> | `project-manager-scrum-master` | Agile delivery, sprints |

</td>
<td>

### Orchestration & Integration
| | Agent | Role |
|:---:|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/apachekafka/darkorange"> | `chief-operations-orchestrator` | Central coordinator |
| <img width="16" src="https://cdn.simpleicons.org/stackblitz/darkorange"> | `team-configurator` | Stack detection, setup |
| <img width="16" src="https://cdn.simpleicons.org/zapier/darkorange"> | `integration-specialist` | MCP, APIs, OAuth |

</td>
</tr>
</table>

<details>
<summary><strong>Engineering Division - Core Development (4 agents)</strong></summary>

| | Agent | Role | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/swagger/green"> | `api-architect` | REST/GraphQL API design | opus |
| <img width="16" src="https://cdn.simpleicons.org/graphql/green"> | `graphql-architect` | Schemas, federation, subscriptions | opus |
| <img width="16" src="https://cdn.simpleicons.org/fastapi/green"> | `backend-developer` | Server-side APIs, business logic | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/css3/green"> | `frontend-developer` | UI frameworks, responsive design | sonnet |

</details>

<details>
<summary><strong>Engineering Division - Framework Specialists (19 agents)</strong></summary>

**Python & Web Frameworks**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/django/green"> | `django-expert` | django-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/laravel/green"> | `laravel-expert` | laravel-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/rubyonrails/green"> | `rails-expert` | rails-patterns | sonnet |

**JavaScript & Frontend Frameworks**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/react/green"> | `react-expert` | react-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/typescript/green"> | `react-typescript-expert` | react-patterns, typescript-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/vuedotjs/green"> | `vue-expert` | vue-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/nextdotjs/green"> | `nextjs-expert` | nextjs-patterns | sonnet |

**Backend Languages**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/spring/green"> | `java-expert` | java-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/go/green"> | `go-expert` | go-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/rust/green"> | `rust-expert` | -- | sonnet |

**Data & Finance**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/postgresql/green"> | `database-expert` | -- | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/bloomberg/green"> | `financial-systems-expert` | financial-trading-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/bitcoin/green"> | `crypto-api-developer` | crypto-defi-patterns | sonnet |

**UI & Styling**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/tailwindcss/green"> | `tailwind-css-expert` | tailwind-patterns | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/antdesign/green"> | `antd-ui-developer` | antd-patterns | sonnet |

**CAD, BIM & Game Engines**

| | Agent | Skills Preloaded | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/unrealengine/green"> | `unreal-engine-expert` | -- | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/dassaultsystemes/green"> | `catia-design-expert` | -- | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/autodesk/green"> | `autodesk-cloud-construction-expert` | -- | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/autodesk/green"> | `revit-bim-expert` | -- | sonnet |

</details>

<details>
<summary><strong>Engineering Division - Code Excellence Guild (8 agents)</strong></summary>

| | Agent | Role | Memory |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/codereview/green"> | `code-reviewer` | Security-aware PR reviews (opus) | project |
| <img width="16" src="https://cdn.simpleicons.org/files/green"> | `code-archaeologist` | Legacy codebase analysis (opus) | project |
| <img width="16" src="https://cdn.simpleicons.org/readthedocs/green"> | `documentation-specialist` | READMEs, API docs, guides (sonnet) | -- |
| <img width="16" src="https://cdn.simpleicons.org/speedtest/green"> | `performance-optimizer` | Bottleneck diagnosis | -- |
| <img width="16" src="https://cdn.simpleicons.org/w3c/green"> | `accessibility-specialist` | WCAG 2.1 AA/AAA | -- |
| <img width="16" src="https://cdn.simpleicons.org/visualstudiocode/green"> | `noe-general-purpose` | Versatile multi-language | -- |
| <img width="16" src="https://cdn.simpleicons.org/gnometerminal/green"> | `noe-statusline-setup` | Terminal/shell config | -- |
| <img width="16" src="https://cdn.simpleicons.org/windowsterminal/green"> | `output-style-setup` | CLI output, ANSI colors | -- |

</details>

<details>
<summary><strong>Quality Assurance Battalion (4 agents)</strong></summary>

| | Agent | Role | Skills |
|:---:|:---|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/testinglibrary/crimson"> | `qa-test-planner` | Test strategy, case design | -- |
| <img width="16" src="https://cdn.simpleicons.org/pytest/crimson"> | `qa-engineer` | Automated suites, CI/CD | pytest, semgrep, pipeline-quality |
| <img width="16" src="https://cdn.simpleicons.org/selenium/crimson"> | `automated-test-scripter` | Test framework implementation | pytest, semgrep |
| <img width="16" src="https://cdn.simpleicons.org/percy/crimson"> | `visual-regression-specialist` | UI consistency, visual defects | -- |

</details>

<details>
<summary><strong>Security Operations (2 agents)</strong></summary>

| | Agent | Role | Memory |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/snyk/orange"> | `cyber-sentinel` | Vulnerability scanning, audits (opus) | project |
| <img width="16" src="https://cdn.simpleicons.org/bitwarden/orange"> | `storage-security-specialist` | Data protection, encryption | -- |

</details>

<details>
<summary><strong>Infrastructure & Platform (7 agents)</strong></summary>

| | Agent | Role | Skills |
|:---:|:---|:---|:---|
| <img width="16" src="https://cdn.simpleicons.org/githubactions/orange"> | `devops-engineer` | CI/CD, automation | github-actions, k8s, semgrep, pipelines |
| <img width="16" src="https://cdn.simpleicons.org/amazonaws/orange"> | `cloud-architect` | Cloud infra, IaC | terraform-patterns |
| <img width="16" src="https://cdn.simpleicons.org/linux/orange"> | `infrastructure-specialist` | Servers, networking | -- |
| <img width="16" src="https://cdn.simpleicons.org/backstage/orange"> | `platform-engineer` | Developer platforms, DevEx | -- |
| <img width="16" src="https://cdn.simpleicons.org/pagerduty/orange"> | `sre-specialist` | SLO/SLI, incident mgmt | -- |
| <img width="16" src="https://cdn.simpleicons.org/grafana/orange"> | `observability-engineer` | Metrics, logs, traces | -- |
| <img width="16" src="https://cdn.simpleicons.org/apachekafka/orange"> | `message-queue-specialist` | Kafka, RabbitMQ, events | -- |

</details>

<details>
<summary><strong>AI & Machine Learning Division (5 agents)</strong></summary>

| | Agent | Role | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/openai/purple"> | `ai-strategist` | AI opportunities, vision | opus |
| <img width="16" src="https://cdn.simpleicons.org/jupyter/purple"> | `data-scientist` | EDA, modeling, ML prototyping | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/apacheairflow/purple"> | `data-engineer` | ETL pipelines, data platforms | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/mlflow/purple"> | `ml-engineer` | MLOps, model productionization | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/datadog/purple"> | `aiops-specialist` | ML model lifecycle, ops health | sonnet |

</details>

<details>
<summary><strong>Mobile Development Wing (3 agents)</strong></summary>

| | Agent | Role | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/android/teal"> | `mobile-architect` | Cross-platform strategy | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/apple/teal"> | `ios-developer` | Swift/SwiftUI, App Store | sonnet |
| <img width="16" src="https://cdn.simpleicons.org/android/teal"> | `android-developer` | Kotlin/Compose, Play Store | sonnet |

</details>

<details>
<summary><strong>Construction Industry Division (1 agent)</strong></summary>

| | Agent | Role | Model |
|:---:|:---|:---|:---:|
| <img width="16" src="https://cdn.simpleicons.org/autodesk/sienna"> | `construction-ai-orchestrator` | IMPARARIA AI-Stimate/Takeoff/Coordinate | sonnet |

</details>

<details>
<summary><strong>Content & Localization Wing (4 agents)</strong></summary>

| | Agent | Role | Model | Skills |
|:---:|:---|:---|:---:|:---|
| <img width="16" src="https://cdn.simpleicons.org/bookstack/goldenrod"> | `book-author` | Drafting, ghostwriting, narrative voice | opus | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/grammarly/goldenrod"> | `book-editor` | Developmental editing, copy editing, proofread | opus | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/leanpub/goldenrod"> | `publishing-specialist` | KDP, IngramSpark, metadata, ISBNs | sonnet | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/googletranslate/goldenrod"> | `translation-localization-specialist` | Multilingual translation with cultural fidelity | sonnet | humanizer |

</details>

<details>
<summary><strong>Business Development Wing (6 agents)</strong></summary>

| | Agent | Role | Model | Skills |
|:---:|:---|:---|:---:|:---|
| <img width="16" src="https://cdn.simpleicons.org/salesforce/deepskyblue"> | `business-development-manager` | Pipeline strategy, deal lifecycle, win/loss | opus | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/mailchimp/deepskyblue"> | `lead-generation-specialist` | Prospecting, outreach, lead scoring | sonnet | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/docusign/deepskyblue"> | `proposal-architect` | RFP response, proposals, compliance matrices | opus | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/hubspot/deepskyblue"> | `client-success-manager` | Client lifecycle, retention, renewals | opus | humanizer |
| <img width="16" src="https://cdn.simpleicons.org/statista/deepskyblue"> | `market-intelligence-analyst` | Competitive intel, market analysis, pricing | opus | -- |
| <img width="16" src="https://cdn.simpleicons.org/buffer/deepskyblue"> | `social-media-strategist` | Social content, paid ads, campaigns | sonnet | humanizer, adspirer |

</details>

---

## Organization at a Glance

```
agents/
  00_Executive_Wing/              (2)   Strategic vision & portfolio management
  01_Strategy_and_Planning/       (5)   Architecture, requirements, UX design
  02_Project_Management/          (1)   Agile delivery & sprint management
  03_Engineering_Division/       (31)   Core dev + 19 framework specialists + 8 code excellence
  04_Quality_Assurance/           (4)   Testing strategy, automation, visual regression
  05_SecOps_and_Infrastructure/   (9)   Security, DevOps, cloud, SRE, observability
  06_AI_and_ML_Division/          (5)   Data science, ML engineering, AIOps
  07_Orchestrators/               (3)   Coordination, team config, MCP integration
  08_Mobile_Development/          (3)   iOS, Android, cross-platform architecture
  09_Construction_Industry/       (1)   Construction AI (IMPARARIA methodology)
  10_Content_and_Localization/    (4)   Books, publishing, translation, localization
  11_Business_Development/        (6)   BD pipeline, proposals, social media, market intel
                                 ----
                                  74 agents total
```

---

## Key Capabilities

### Claude Agent SDK Features

| Feature | Description |
|:---|:---|
| **Claude Opus 5.5** | `opus` alias resolves to `claude-opus-5-5`. Fable 5.1-level on most work at $4/$20 (20% below Opus 5), >30% faster output, fewer tokens per task. Thinking always on, **default effort `medium`**, sharper vision and computer use, clearer progress reports. Needs Claude Code v2.1.280+ |
| **Claude Sonnet 5.5** | `sonnet` alias resolves to `claude-sonnet-5-5` (Claude Code v2.1.284+, Anthropic API) — the default workhorse: same $2/$10 as Sonnet 5 (Opus 5.5 is exactly 2×), 1M context, >30% faster output, near-Opus on agentic coding, knowledge work, and computer use. **Default effort `medium`** in Claude Code. v4.2.0 moved four well-scoped agents to it (**21 `opus` / 53 `sonnet`**). On Bedrock, Vertex, Foundry, and Claude Platform on AWS the alias doesn't move: pin `ANTHROPIC_DEFAULT_SONNET_MODEL` |
| **[Claude Haiku 5.5](https://www.anthropic.com/claude-haiku-5-5)** | `haiku` alias resolves to `claude-haiku-5-5` (Claude Code v2.1.293+, Anthropic API) — **per-invocation only**, never in frontmatter (roster stays **21 `opus` / 53 `sonnet` / 0 `haiku`**). $0.10/$0.50 per Mtok at ≤100K-token prompts (20× cheaper than Sonnet 5.5), 1M context, 128K output, fastest Claude model at standard speed. Leads pass `model: haiku` for read-only sweeps, log/CI digests, bulk extraction or classification, and council pre-reads. Terminal-Bench 4.0 39.2% vs Sonnet 5.5's 70.6%, so never for edits, review, security, or architecture. Third-party providers: pin `ANTHROPIC_DEFAULT_HAIKU_MODEL` |
| **Subagent Coordination** | Parallel processing with isolated context windows; background by default, nested to depth 3. The roster ships **delegation caps** rather than fan-out prompts, plus elapsed-time budgets that help Opus 5.5 teams finish sooner |
| **Dynamic Workflows** | Plan a task, then spin up parallel verified subagents in one session. Defaults to a medium size guideline (<15 agents) via `workflowSizeGuideline` |
| **Recurring Tasks (`/loop`)** | Session-level scheduler — repeat a prompt on a cadence (or self-paced), auto-expires after 7 days. Nine recurring agents (aiops, sre, observability, devops, BD wing) carry `Recurring Work (/loop)` notes |
| **Agent Teams** (experimental) | Multi-agent parallel work with shared task lists (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`) |
| **Mid-conversation system messages** | `role: "system"` after a user turn (no beta header) — preserves prompt cache on long agentic loops |
| **Task Budgets** (beta) | Advisory token countdown across a full agentic loop (`task-budgets-2026-03-13` beta header) |
| **Context Compaction** | Automatic summarization at 80% usage (47% token reduction) |
| **Persistent Memory** | 13 agents retain project knowledge across sessions via `memory: project` |
| **Skills Preloading** | 18 specialists preload matching skills at startup via `skills:` frontmatter |
| **Permission Modes** | 16 code-writing agents use `permissionMode: acceptEdits` for frictionless flow |
| **MCP Integration** | External services (Slack, GitHub, Jira, Figma, Sentry) via Model Context Protocol |
| **Worktree Isolation** | Subagents work in isolated git worktrees for parallel development |
| **Official Plugins** | Auto-detection and setup of Anthropic official plugins (GitHub, Slack, Jira, etc.) |
| **Semgrep SAST** | Automated security scanning via CLI and MCP plugin integration |
| **Universal Pipelines** | Stack-adaptive quality gates and full build pipelines |
| **Claude Cowork** (research preview) | Full 74-agent roster + 35 skills load in Cowork — Anthropic's agentic surface for non-technical knowledge work, now on web and mobile |

### Thinking Policies & Budgets

Scratchpad token budgets (internal reasoning) mapped to Opus 5.5 effort levels:

| Complexity | Tokens | Effort Level | Agents |
|:---|:---:|:---:|:---|
| High | 600-800 | `high` / `xhigh` | Solution, UX/UI, API, Cloud Architects |
| Medium | 400-600 | `medium` / `high` | Business/Functional Analysts, QA Planner, AI Strategist |
| Medium-Low | 200-300 | `medium` | Framework Specialists, DevOps, Security |
| Low | 100-200 | `low` / `medium` | Backend/Frontend Devs, QA Engineer, Performance |
| Orchestration | <=300 | `medium` | Chief Operations Orchestrator, Team Configurator |

On Opus 5.5, effort defaults to `medium` on all surfaces (API and Claude Code), and Sonnet 5.5 also defaults to `medium` in Claude Code. Thinking can't be disabled on either, so effort is the only dial. Opus 5.5 at `medium` matches or beats Opus 5 at `high`, and Sonnet 5.5 at `medium` beat Sonnet 5 at `high` on most agentic coding evals. Reserve `xhigh`/`max` for measured gains, since Opus 5.5 thinks more per turn at the same level. Override per-agent via `effort:` frontmatter only when warranted.

### Official Plugin Integrations

The deploy script auto-detects and offers to configure these official Anthropic plugins:

| Plugin | Category | Best For |
|:---|:---|:---|
| **GitHub** | Development | code-reviewer, devops-engineer |
| **Slack** | Communication | chief-operations-orchestrator, program-manager, client-success-manager |
| **Jira** | Project Management | project-manager-scrum-master, product-manager |
| **Linear** | Project Management | product-manager, business-development-manager |
| **Figma** | Design | ux-ui-architect, frontend-developer |
| **Sentry** | Monitoring | sre-specialist, observability-engineer |
| **Vercel** | Deployment | nextjs-expert, devops-engineer |
| **Firebase** | Backend | mobile-architect, backend-developer |
| **Supabase** | Database | database-expert, backend-developer |
| **Notion** | Documentation | documentation-specialist, business-analyst, proposal-architect |
| **Confluence** | Documentation | functional-analyst |
| **Asana** | Project Management | program-manager |

---

## Agent Skills System

**35 custom skills** + 9 official Anthropic skills with progressive 3-level loading.

### How Skills Work

| Aspect | Agents | Skills |
|:---|:---|:---|
| **What** | Team members (74 specialists) | Training manuals & toolkits |
| **Where** | `~/.claude/agents/` | `~/.claude/skills/` |
| **Loading** | Task-based spawning | Progressive disclosure |

### Skills Library

<details>
<summary><strong>Official Anthropic Skills (9)</strong></summary>

| Skill | Purpose |
|:---|:---|
| pdf | PDF manipulation, forms, extraction |
| docx | Word document creation/editing |
| pptx | PowerPoint presentations |
| xlsx | Excel with formulas and charts |
| mcp-builder | MCP server development |
| webapp-testing | Playwright UI testing |
| skill-creator | Interactive skill development |
| artifacts-builder | React/Tailwind components |
| canvas-design | Visual art creation |

</details>

<details>
<summary><strong>Framework Patterns (8 skills)</strong></summary>

| Skill | Framework | Preloaded By |
|:---|:---|:---|
| django-patterns | Django ORM, DRF, auth | django-expert |
| react-patterns | React hooks, performance | react-expert, react-typescript-expert |
| vue-patterns | Vue 3 Composition API, Pinia | vue-expert |
| nextjs-patterns | Next.js 14 App Router, RSC | nextjs-expert |
| rails-patterns | Ruby on Rails, ActiveRecord | rails-expert |
| java-patterns | Spring Boot, JPA, microservices | java-expert |
| go-patterns | Concurrency, interfaces | go-expert |
| laravel-patterns | Eloquent, API resources | laravel-expert |

</details>

<details>
<summary><strong>Security & DevOps (8 skills)</strong></summary>

| Skill | Purpose | Preloaded By |
|:---|:---|:---|
| security-audit | OWASP Top 10 checklist | cyber-sentinel |
| semgrep-sast | SAST scanning + MCP plugin | cyber-sentinel, code-reviewer, qa-engineer |
| pipeline-quality | Universal quality gate — lint, types, build, 3-part security gate, tests, happy/non-happy/edge matrix, dead code, dep audit, simplify + severity-rated review. Stops before git | code-reviewer, qa-engineer, devops-engineer |
| pipeline-full-build-cloud | Standalone release chain for web/API apps on a VPS or container platform — failsafe backup with remote DB dump, quality gate, container build with SBOM and CVE gate, staging validation against a restored production schema, deploy over SSH, production smoke, one-command rollback, app-scoped cleanup | devops-engineer, qa-engineer |
| pipeline-full-build-desktop | Standalone release chain for installable desktop apps — failsafe backup, quality gate, native module rebuilds against the Electron ABI, code signing and notarization, packaged-binary launch/offline/clean-VM validation, staged update-feed publish, telemetry gate, local cleanup | devops-engineer, qa-engineer |
| github-actions | CI/CD templates | devops-engineer |
| kubernetes-deployment | K8s patterns, autoscaling | devops-engineer |
| terraform-patterns | IaC modules, state mgmt | cloud-architect |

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
| council-of-experts | Workflow Automation (convene a 3–5 agent panel: independent review, cross-critique, ranked verdict) |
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
| [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md) | Upgrading from v1.x to v2.0+ |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Community contribution guidelines |
| [docs/SDK_COMPLIANCE_REPORT.md](docs/SDK_COMPLIANCE_REPORT.md) | 10/10 SDK compliance certification |
| [docs/CONTEXT_ENGINEERING.md](docs/CONTEXT_ENGINEERING.md) | Context management best practices |
| [docs/rules/](docs/rules/) | Modular rule files (7 files) |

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

All 74 agents support both natural language invocation (v2+) and explicit agent mentions (v1 legacy). No breaking changes.

</details>

---

## Contributing

Contributions are welcome! See **[CONTRIBUTING.md](CONTRIBUTING.md)** for guidelines.

1. Fork the project
2. Create your feature branch (`git checkout -b feature/AmazingNewAgent`)
3. Follow the [Agent Development Guidelines](CONTRIBUTING.md#agent-development-guidelines)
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

**Nation of Elites v4.4.2** -- Claude Opus 5.5 + Sonnet 5.5 + Haiku 5.5 | 74 Agents | 12 Divisions | 35 Skills | Council of Experts | Claude Code + Cowork | Dynamic Workflows | /loop Recurring Tasks | Task Budgets | Adaptive Thinking | BD & Content Wings | Official Plugins | Agent Teams | Semgrep SAST

*[Yassine Boumiza](https://boumiza.com)*

</div>
