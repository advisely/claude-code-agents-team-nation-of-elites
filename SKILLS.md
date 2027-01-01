# Agent Skills Documentation - Nation of Elites

## What are Agent Skills?

**Agent Skills** are procedural knowledge packages that extend Claude's capabilities through progressive disclosure, executable code, and modular expertise. Think of them as training manuals and toolkits that the main session and agents can access when needed.

### The Fundamental Distinction

| Aspect | **Agents** | **Skills** |
|--------|------------|------------|
| **Role** | Report-only gates and built-in workers | Training manuals & toolkits |
| **Location** | `~/.claude/agents/` | `~/.claude/skills/` |
| **Purpose** | Who performs work | What knowledge they access |
| **Loading** | Spawned for a task | Progressive disclosure (3 levels) |
| **Format** | Markdown with YAML frontmatter | `SKILL.md` with bundled resources |
| **Execution** | Do or review the work | Provide procedures & executable code |

**Key Principle**: Agents USE skills. A `general-purpose` worker briefed as a Django developer might invoke the `django-patterns` skill (knowledge) or `xlsx` skill (tool) to enhance their work.

---

## Progressive Disclosure Architecture

Skills minimize context usage through three-level loading:

### Level 1: Metadata (Always Loaded)
- Skill name and description loaded into system prompt
- Claude decides relevance without loading full content
- Zero context overhead until skill is needed

```yaml
---
name: django-patterns
description: Django best practices, ORM optimization, and REST API patterns
---
```

### Level 2: Core Instructions (Loaded When Relevant)
- Full `SKILL.md` with procedures and guidance
- Loaded only when Claude identifies task match
- Contains primary procedural knowledge

```markdown
# Django Development Patterns

## When to Use This Skill
- Building Django REST API backends
- Implementing authentication

## Core Patterns
### API View Architecture
...
```

### Level 3: Additional Resources (On-Demand)
- Referenced files, scripts, templates
- Loaded only when specific sub-context needed
- Can include executable code

```markdown
## Additional Resources
See [security.md](security.md) for Django security hardening.
See [templates/](templates/) for project scaffolding.
```

**Example**: PDF skill loads metadata always, full instructions when user mentions PDFs, form-filling procedures only when filling forms.

---

## Available Skills

### Official Anthropic Skills (Provided by Claude)

Claude Code, Cowork and the Claude apps already provide these on most setups, so the deploy script does not copy them: a second copy lists each skill twice. To add the missing ones under `~/.claude/skills/`, deploy with `--with-official-skills` (`-WithOfficialSkills` on Windows).

#### Document Processing
- **pdf** - PDF manipulation, form filling, extraction, merging
  - Creating professional technical specifications
  - Filling out forms programmatically
  - Extracting data from existing PDFs
  - Merging multiple PDFs into one

- **docx** - Word document creation, editing, formatting
  - Creating formatted documentation
  - Generating reports with styling
  - Building document templates
  - Adding headers, footers, tables

- **pptx** - PowerPoint presentation generation and styling
  - Architecture overview presentations
  - Onboarding slide decks
  - Training materials
  - Chart and diagram generation

- **xlsx** - Excel operations with formulas, charts, data validation
  - API endpoint catalogs
  - Configuration matrices
  - Data dictionaries
  - Complex formulas and pivot tables

#### Development Tools
- **mcp-builder** - MCP server development guidance and templates
  - Creating custom MCP servers
  - OAuth flow implementation
  - API integration patterns
  - Security best practices

- **webapp-testing** - Playwright-based UI testing automation
  - Automated browser testing
  - Visual regression testing
  - End-to-end test scenarios
  - Multi-browser compatibility

- **skill-creator** - Interactive skill development assistant
  - Creating new custom skills
  - Following skill structure guidelines
  - Progressive disclosure patterns
  - Skill validation

#### Design Tools
- **web-artifacts-builder** - Complex HTML artifacts with React/Tailwind
  - Building interactive React components
  - Tailwind CSS styling
  - shadcn/ui integration
  - Responsive design patterns

- **canvas-design** - Visual art creation in PNG/PDF formats
  - Graphic design principles
  - Color theory and composition
  - Logo and icon design
  - Visual asset creation

### Custom Nation of Elites Skills (Included in Repository)

#### Framework Patterns (8 skills)
- **django-patterns** - Django ORM, DRF, authentication, testing
  - Authentication and authorization patterns
  - Database optimization with select_related/prefetch_related
  - Django REST Framework serializers
  - Service layer pattern
  - Background jobs with Celery

- **react-patterns** - React components, hooks, performance optimization
  - Component architecture patterns
  - Custom hooks (useFetch, useForm)
  - State management (Context + useReducer)
  - Performance optimization (useMemo, useCallback, React.memo)
  - Error boundaries and testing

- **vue-patterns** - Vue 3 Composition API, Pinia state management
  - Composition API with `<script setup>`
  - Composables for reusable logic
  - Pinia for state management
  - Vue Router patterns
  - Async components & Suspense

- **nextjs-patterns** - Next.js 14 App Router, Server Components, Server Actions
  - App Router structure
  - Server Components (default) vs Client Components
  - Server Actions for mutations
  - Dynamic routes & metadata
  - Streaming & Suspense

- **rails-patterns** - Ruby on Rails, ActiveRecord, RESTful APIs
  - ActiveRecord associations and scopes
  - Controller patterns and service objects
  - Background jobs with Sidekiq
  - Concerns for shared behavior
  - RSpec testing patterns

- **java-patterns** - Java Spring Boot, JPA/Hibernate, microservices
  - Layered architecture (Controller, Service, Repository)
  - Entity mapping with JPA
  - DTO pattern with MapStruct
  - Global exception handling
  - Spring Security configuration

- **go-patterns** - Go concurrency, interfaces, idiomatic patterns
  - Interface design patterns
  - Error handling and wrapping
  - Concurrency patterns (worker pools, context cancellation)
  - HTTP server patterns
  - Middleware pattern

- **laravel-patterns** - Laravel Eloquent, API resources, authentication
  - MVC architecture patterns
  - Eloquent ORM best practices
  - API resources and collections
  - Laravel Sanctum authentication
  - Form request validation

#### UI/Styling Patterns (2 skills)
- **tailwind-patterns** - Tailwind utility-first CSS, responsive design
  - Component patterns with utility classes
  - Responsive design (mobile-first)
  - Custom Tailwind configuration
  - Dark mode implementation
  - Optimization with PurgeCSS

- **antd-patterns** - Ant Design React components, enterprise UI
  - Form patterns with Form.useForm()
  - Table with actions and sorting
  - Custom theming with ConfigProvider
  - TypeScript integration
  - Professional dashboard components

#### Security & DevOps (8 skills)
- **security-audit** - OWASP Top 10 security checklist
  - OWASP Top 10 (2021) comprehensive checklist
  - Authentication and authorization patterns
  - Input validation and sanitization
  - Cryptographic best practices
  - Security logging and monitoring

- **semgrep-sast** - Semgrep SAST scanning and MCP plugin integration - since v3.6.0
  - Static analysis security testing via Semgrep CLI and MCP plugin
  - Default, OWASP, and secrets rule packs
  - Custom rule writing with pattern operators
  - Supply chain / dependency vulnerability scanning
  - CI/CD integration templates (GitHub Actions)
  - Severity mapping to NoE quality gates

- **pipeline-quality** - Universal quality gate pipeline - since v3.6.0, consolidated in v4.0.0
  - Auto-detects project stack (Python, Node, Rust, Go, Ruby, PHP, Java)
  - 15-step gate: deterministic checks (0-9) — lint, type check, build, **four-part security gate** (now with a gitleaks secret scan), tests, **test case matrix**, local E2E (Playwright), dead code detection, dependency audit
  - Security gate: `security-guidance` readiness probe → Semgrep SAST → `/security-review`; records **NOT RUN** rather than passing a check that never executed
  - Test case matrix enforces happy path, non-happy path, and edge case coverage per changed behavior — plus an assertion-quality check that catches tests which run but assert nothing
  - Reasoning fan-out (10-11): parallel simplification pass (behavior-preserving: reuse, efficiency, altitude, naming) and a severity-rated correctness/security/performance review delegated to the `code-reviewer` agent — any 🔴 Critical / 🟠 High finding blocks
  - Consuming gates (12-14): zero-debt gate, no-regression gate, local worker purge
  - Dead code tools: Vulture/Ruff (Python), Knip/ts-prune/ESLint (Node/TS), Staticcheck (Go), Debride (Ruby), Psalm (PHP), SpotBugs (Java)
  - Invoked by `/feature-workflow`, `/pr-ready`, and both `pipeline-full-build-*` variants instead of inline checklists
  - Stack-adaptive for desktop (Electron+Python) and cloud (web/API) projects; standardized output report format. Invoke it in CI as **one opaque step** — re-listing its individual checks in a workflow file creates a second, lossy definition of the gate. See the `github-actions` skill for a fuller workflow that still calls this gate as a single step

- **pipeline-full-build-desktop** - Desktop release chain (Electron + Python) - since v3.16.0, standalone chain since v4.0.0
  - 16 steps (0-15): preflight → failsafe backup & retention proof → `/pipeline-quality` → version bump → commit → merge to main (gate re-run post-rebase) → push
  - **Step 7 local compilation**: TypeScript main + renderer, native module rebuild against the **Electron ABI** (not system Node), per-module load verification under the Electron runtime, frozen Python sidecar via PyInstaller
  - **Step 8 package + sign**: electron-builder per platform, then Windows signtool verification, macOS codesign + hardened runtime + notarization staple check, Linux GPG detached signature, signed SHA256SUMS
  - **Step 9 artifact validation** (no cloud equivalent): installer size/asar hygiene, **launch smoke test of the packaged binary**, clean-profile first-run, offline start, cross-platform matrix (universal binary check, deb dependency graph)
  - **Step 11 distribution**: update feed version + checksum verification, staged percentage rollout (`stagingPercentage`), clean-VM install smoke, store submissions. **There is no server-side rollback** — halting the feed stops new installs only; clients that already updated need a superseding release
  - **Steps 12-15**: post-publish verification & rollback gate, documentation, local worker purge, app-scoped cleanup
  - Adds Electron security gates to **Step 2** (alongside `/pipeline-quality`): blocks `nodeIntegration: true`, `contextIsolation: false`, `webSecurity: false`
  - Post-deploy verification is telemetry-based (crash-free sessions, update adoption) — desktop cannot be rolled back server-side

- **pipeline-full-build-cloud** - Cloud release chain (web/API/container) - since v3.16.0, standalone chain since v4.0.0
  - 14 steps (0-13): preflight → failsafe backup & retention proof → `/pipeline-quality` → version bump → commit → merge to main (gate re-run post-rebase) → push
  - **Step 7 build**: reproducible build with `SOURCE_DATE_EPOCH`, trimmed Go/Rust release binaries, container image with provenance labels, credential-in-layer check, **SBOM** via syft, Trivy CVE gate (HIGH/CRITICAL, `--ignore-unfixed`), cosign image signing, staging validation (container smoke incl. SIGTERM handling, migration dry-run up/down/up against a **restored production schema** with lock inspection, Pact contract tests, k6 load thresholds)
  - **Step 8 deploy to production**: **VPS + `docker compose` over SSH** as the primary path — a deploy-time assertion that the compose file resolves `image: ${APP_IMAGE}:${APP_VERSION}` (a deploy that could not be reversed fails here, loudly, rather than silently at rollback time), an explicit `RSYNC_EXCLUDES` list guarding the `--delete` sync, a rollback target captured as both a version pin and an image ID, and a health gate before success. Kubernetes — with its canary and `kubectl rollout undo` — is documented as a secondary branch
  - **Step 9 production E2E**: critical-path tests with temporary accounts, mandatory teardown, and an orphan sweep
  - **Steps 10-13**: post-deploy verification & rollback gate, documentation, worker purge (local + VPS), app-scoped cleanup — VPS is multi-app, so host-wide prunes are forbidden
  - Adds infra gates to **Step 7b**: hadolint, non-root user check, secret-in-Dockerfile check, `docker compose config -q` validation, down-migration presence check, and `kubectl --dry-run=server` / `helm lint` on the Kubernetes secondary path
  - Rollback is one command — rewrite `APP_VERSION` in the remote `.env` and `docker compose up -d --no-build` — and it stays real because the compose file is asserted at deploy time to resolve that pin, and Step 13 retains the image it points at by image ID

- **github-actions** - CI/CD pipeline templates
  - Node.js CI/CD pipelines
  - Python Django workflows
  - Docker build and push
  - Kubernetes deployment
  - Security scanning (Snyk, CodeQL, TruffleHog)

- **kubernetes-deployment** - K8s deployments, autoscaling, services
  - Deployment and Service configurations
  - Horizontal Pod Autoscaler
  - ConfigMaps and Secrets
  - Ingress configuration
  - Production best practices

- **terraform-patterns** - Infrastructure as Code, modules
  - Reusable module structure
  - Remote state management
  - Multi-environment setup
  - Provider versioning
  - State locking with DynamoDB

#### Specialized Domains (2 skills)
- **financial-trading-patterns** - Algorithmic trading, risk management
  - Order Management System
  - Risk management patterns
  - Strategy backtesting
  - Market data handling
  - Position sizing algorithms

- **crypto-defi-patterns** - Cryptocurrency, DeFi, blockchain integration
  - Web3 integration with ethers.js
  - Smart contract interaction
  - Wallet management (HD wallets)
  - Exchange API integration (CCXT)
  - DeFi protocol patterns

#### Testing (1 skill)
- **pytest-patterns** - Python testing with pytest
  - Fixture patterns
  - Parametrized testing
  - Mocking with unittest.mock
  - Django testing with pytest-django
  - Coverage reporting

#### Writing Quality (1 skill) - since v3.8.1
- **humanizer** - Remove signs of AI-generated writing from text
  - Based on Wikipedia's "Signs of AI writing" guide (29 patterns across 5 categories)
  - Content patterns: significance inflation, name-dropping, vague claims
  - Language patterns: AI vocabulary, copula avoidance, false parallelisms, rule-of-three
  - Style patterns: em dash overuse, boldface abuse, title-case headings, emoji decoration
  - Communication patterns: chatbot artifacts, sycophantic tone, knowledge-cutoff disclaimers
  - Filler/hedging: redundant phrases, excessive qualifiers, generic positive conclusions
  - Voice calibration: match a user's personal writing style from samples
  - Multi-pass auditing: draft rewrite, AI-ism detection audit, final revision

#### Quality Assurance (1 skill)
- **silent-failure-audit** - Detect silent failures in status/health/detection code
  - 7 mandatory checks for truthfulness of status reports
  - Catches hardcoded status, swallowed errors, stale data, no-op handlers
  - Security checks for info disclosure, persistence integrity, status spoofing
  - Environment-diversity test case templates
  - CLAUDE.md template for project-level enforcement

#### Workflow Automation (5 skills) - since v3.2.0 (`council-of-experts` added in v4.3.0, `release-cycle` in v4.4.0)
- **feature-workflow** - Complete 7-phase development workflow
  - Plan → Implement → Test → Validate Edge Cases → Simplify → Review → Document
  - User confirmation at quality gates
  - Rollback protocol for failures
  - Invoke with `/feature-workflow [description]`

- **quick-fix** - Rapid 4-step bug fix workflow
  - Diagnose → Fix → Test → Output
  - Fast-track for simple bugs
  - Skip planning overhead
  - Invoke with `/quick-fix [bug description]`

- **pr-ready** - Complete PR workflow with git operations
  - Quality checks (tests, lint, types, security)
  - Code simplification pass
  - Git commit with conventional commits
  - Push to remote, create PR with GitHub CLI
  - Optional release creation with version bump
  - Invoke with `/pr-ready [--release minor]`

- **council-of-experts** - Convene a panel of 3-5 lenses to audit, analyze and deliberate on one artifact (since v4.3.0)
  - Panels by artifact type: feature spec, bug fix, architecture/ADR, security change, API contract, data/ML, mobile, UI/UX, BD proposal, content, release plan
  - Independent parallel first opinions → one targeted cross-critique round on disputed items → ranked verdict with recorded dissent
  - Runs in the main session (not an agent) with three user checkpoints, so the user can steer; review is read-only
  - Optional per-invocation `model: haiku` fact-gathering pre-read for large artifacts; panel seats keep their own models
  - Replaces ad-hoc "council of experts" prompting; triggers on "council of experts", "panel of experts", "deliberate"
  - Invoke with `/council-of-experts [artifact or question]`

- **release-cycle** - Run one release from the roadmap to production without scope drift (since v4.4.0)
  - Locks the release to open rows of the committed roadmap; done, frozen, deferred, and unlisted items are refused
  - A skill-scoped hook denies file edits outside the active item, and commits, pushes, tags, and deploys that contain out-of-scope files
  - Items run one at a time in priority order and close only with proof; other problems are reported, not fixed
  - Only the user can change the scope, by sending `approve scope: <ID>` or `unlock scope`
  - Does not finish a cycle until what stays open is recorded in `KNOWN_ISSUES.md`, or you are told that nothing is (v5.1.0)
  - Reads an approval strictly and tells back how it read it; does not finish while a file inside the scope is uncommitted (v5.2.0)
  - Refuses `done`, `finish`, tag and deploy until tests, simplify, review and security have a recorded proof for each item (mutation too, where it is asked for), and the gate for the cycle; only your typed `approve skip: <ID> <step>` leaves one out (v5.3.0)
  - Creates and keeps a `REFACTOR.md` in your project: a map of the code by section and block, with what each block has been through and when. A cycle that changed code does not finish until the map is updated (v5.4.1)
  - Asks for mutation tests only for items from `KNOWN_ISSUES.md` and passes over `REFACTOR.md`, not for every feature (v5.4.1)
  - Every item names one result a person can see, shown once on real data before any review. After three commits without it (and three after it), after two reviews or three widenings, the item stops until you type `approve more: <ID> rounds`, `reviews` or `files` (v5.4.2)
  - Closes the files of a finished item, and names the other branch instead of calling its proofs stale (v5.4.2)
  - Refuses to start while its hook is not running, and refuses every edit and command when the hook cannot run (v5.4.1)
  - Covers model routing by alias, build and verify order, audit tools, cleanup, status tables, and stop conditions
  - Starting it authorizes commit, merge, push, deploy, and tag for the locked items once the gate passes; edit section 4 to change that
  - Works in Bash, Git Bash, and PowerShell; needs git and Node 18+ on the PATH Claude Code starts with (restart it after installing Node; without Node every edit and command is refused while the skill is active). Tests: `node --test skills/release-cycle/scripts/scope.test.mjs`
  - Invoke with `/release-cycle [roadmap items or priorities]`

#### Core Language Patterns (7 skills) - since v3.2.0
- **nodejs-patterns** - Node.js server-side JavaScript
  - Async patterns (Promise.all, Promise.allSettled)
  - Streams and pipelines
  - Worker threads for CPU-intensive tasks
  - Custom error classes and global handlers
  - Event loop best practices

- **python-patterns** - Modern Python 3.12+
  - Type hints with new syntax (T | None, generics)
  - Dataclasses and Pydantic models
  - Async/await patterns with asyncio
  - Context managers and generators
  - Decorators with ParamSpec

- **fastapi-patterns** - FastAPI web framework
  - Dependency injection with Depends
  - Async database sessions
  - Authentication middleware (JWT, OAuth2)
  - Request/response schemas with Pydantic
  - Background tasks and error handling

- **express-patterns** - Express.js middleware patterns
  - Async handler wrapper
  - Authentication and authorization middleware
  - Validation with Zod
  - Custom error classes and global handler
  - Controller and router patterns

- **typescript-patterns** - Advanced TypeScript
  - Discriminated unions and template literals
  - Mapped types and conditional types
  - Generic constraints and utility types
  - Type guards and assertion functions
  - Builder and repository patterns

- **vite-patterns** - Vite build tool configuration
  - Plugin configuration and custom plugins
  - Code splitting and manual chunks
  - Environment variables with Zod validation
  - Proxy configuration and HMR
  - Vitest testing integration

- **zustand-patterns** - Zustand state management
  - Slices pattern for modular stores
  - Persist, devtools, and immer middleware
  - Optimized selectors with useShallow
  - Async actions with loading states
  - TypeScript store patterns

---

## How Skills Work

### Automatic Skill Discovery

Claude automatically discovers and loads skills based on task context:

```
User Request → Claude analyzes task → Identifies relevant skills → Loads progressively
```

**Example Flow:**
1. User: "Create a Django REST API with authentication"
2. Claude identifies: Django + API + Authentication
3. Skills loaded: `django-patterns` (Level 1 metadata)
4. When writing auth code: `django-patterns` (Level 2 core patterns)
5. When implementing security: `security-audit` (on-demand)

### Skills and Code Execution

Skills can include executable Python/JavaScript code for deterministic operations:

**Why Use Executable Code:**
- More efficient than token generation for sorting, calculations, parsing
- Deterministic and repeatable
- Can leverage standard libraries
- Doesn't load into context until executed

**Example Structure:**
```
skills/pdf-processor/
├── SKILL.md              # Instructions
├── scripts/
│   ├── extract_forms.py  # Extract PDF form fields
│   ├── merge_pdfs.py     # Merge multiple PDFs
│   └── requirements.txt  # Python dependencies
```

**In SKILL.md:**
```markdown
## Extracting Form Fields

To extract form fields from a PDF:

```bash
python scripts/extract_forms.py input.pdf
```

This script uses PyPDF2 to extract all form fields without loading
the PDF content into context.
```

---

## Who Loads a Skill

- **The main session and any worker** load a skill on demand, by name. Name it in the brief when one applies
- **The gate agents** (`code-reviewer`, `cyber-sentinel`) load `semgrep-sast`, `silent-failure-audit` and `security-audit` on demand through the `Skill` tool; nothing is preloaded
- **`council-of-experts`** seats lenses from [panels.md](skills/council-of-experts/panels.md), plus the gate agents when code or security is in scope

`webapp-testing` is an official Anthropic skill; if your setup does not already provide it, add it with `--with-official-skills` and invoke it by name.

---

## Installation

### Automatic Installation (Recommended)

Skills are installed by the deployment script:

```bash
cd claude-code-agents-team-nation-of-elites
bash scripts/deploy_agents.sh                          # the two gates + 35 custom skills
bash scripts/deploy_agents.sh --with-official-skills   # also copy Anthropic's official skills that are missing
```

**What Gets Installed:**
- `~/.claude/agents/` - The two gate agents
- `~/.claude/skills/` - The 35 custom skills

**Overlap check.** Each deploy then reports anything that shares a name with what it installed: this repo also installed as the `noe` plugin, a same-named skill, command or agent from another installed plugin (unless `settings.json` disables it), your own slash command named like a skill, and any same-named file it had to replace (backed up first). It deletes nothing. `--strict` exits with code 3 when it finds something.

### Manual Installation

#### Install Anthropic's Official Skills:
```bash
# Clone Anthropic's skills repository
git clone https://github.com/anthropics/skills.git /tmp/skills

# Copy the ones your setup does not already provide (cp -n never overwrites)
mkdir -p ~/.claude/skills
for s in pdf docx pptx xlsx mcp-builder webapp-testing skill-creator web-artifacts-builder canvas-design; do
  cp -rn "/tmp/skills/skills/$s" ~/.claude/skills/
done

# Cleanup
rm -rf /tmp/skills
```

#### Install Nation of Elites Custom Skills:
```bash
# From the repository root
cp -r skills/* ~/.claude/skills/
```

### Verification

Check installed skills:
```bash
# List all installed skills
find ~/.claude/skills -name "SKILL.md"

# Should show multiple SKILL.md files including:
# - ~/.claude/skills/release-cycle/SKILL.md
# - ~/.claude/skills/django-patterns/SKILL.md
# - ~/.claude/skills/react-patterns/SKILL.md
# - etc.
```

---

## Creating Custom Skills

See [CONTRIBUTING.md](CONTRIBUTING.md) for detailed skill development guidelines.

### Quick Start

1. **Create skill directory:**
```bash
mkdir -p skills/my-skill
```

2. **Create SKILL.md:**
```markdown
---
name: my-skill
description: Brief description of what this skill provides
---

# My Skill Title

## When to Use This Skill
- Scenario 1
- Scenario 2

## Core Instructions
Main procedural knowledge here...

## Additional Resources (Optional)
See [advanced.md](advanced.md) for advanced patterns.
```

3. **Test locally:**
```bash
cp -r skills/my-skill ~/.claude/skills/
# Test with a task that matches the skill's description
```

4. **Submit via Pull Request**

### Skill Structure Guidelines

```
skills/
└── skill-name/
    ├── SKILL.md              # Main skill file (required)
    ├── additional-docs.md    # Extra documentation (optional)
    ├── templates/            # Code templates (optional)
    │   ├── template1.py
    │   └── template2.js
    └── scripts/              # Executable scripts (optional)
        ├── process.py
        └── requirements.txt
```

---

## Best Practices

### For Users

1. **Trust Automatic Loading** - Don't explicitly mention skills; Claude loads them automatically
2. **Describe Tasks Clearly** - Clear task descriptions help Claude identify relevant skills
3. **Name Skills When Delegating** - A worker knows only what the brief says
4. **Audit Third-Party Skills** - Only install skills from trusted sources

### For Developers

1. **Progressive Disclosure** - Structure skills for 3-level loading
2. **Keep Core Lean** - Main SKILL.md should be concise
3. **Bundle Executable Code** - Use scripts for deterministic operations
4. **Write a Precise Description** - It decides when the skill loads
5. **Test Thoroughly** - Verify the skill triggers and works on real tasks

### For the coordinating session

1. **Put skills in the brief** - Name the skills a worker should load
2. **Add a lens line** - State the role and what to check or build; pass the model alias per call
3. **Verify yourself** - Read the diff; do not take a worker's report on trust
4. **Create new skills** - Use `skill-creator` when identifying reusable patterns

See [delegation.md](docs/rules/delegation.md).

---

## Security Considerations

### Skills Security Model

Skills can execute code and provide procedural guidance:

**Risks:**
- Malicious skills could introduce vulnerabilities
- Skills might exfiltrate data
- Bundled scripts could have security issues

**Mitigation:**
- Only install from trusted sources
- Audit skill contents before use
- Review bundled scripts and dependencies
- Check for external network calls

### Trusted Sources

**✅ Trusted:**
- Official Anthropic skills: `github.com/anthropics/skills`
- Nation of Elites custom skills: Included in this repository
- Verified community contributors

**⚠️ Audit Required:**
- Third-party community skills
- Forked or modified skills
- Skills with external dependencies

### Auditing Checklist

Before installing a skill:
- [ ] Read `SKILL.md` completely
- [ ] Review all bundled scripts
- [ ] Check dependencies in `requirements.txt` or `package.json`
- [ ] Verify no suspicious external connections
- [ ] Test in isolated environment first

---

## Troubleshooting

### Skill Not Loading

**Problem**: Skill doesn't seem to be used

**Solutions**:
1. Verify skill is installed: `ls ~/.claude/skills/skill-name`
2. Check SKILL.md has valid YAML frontmatter
3. Ensure task context matches skill description
4. Try more explicit task description

### Skill Conflicts

**Problem**: Multiple skills for similar tasks

**Solution**:
- Skills are designed to be composable
- Claude will load the most relevant skill(s)
- More specific skills take precedence

### Performance Issues

**Problem**: Skills cause slowdown

**Check**:
- Skills should NOT cause slowdown (progressive loading)
- If experiencing issues, check for:
  - Malformed SKILL.md
  - Circular references in resources
  - Very large bundled files

---

## Roadmap

### ✅ v3.1 (Released)
- Laravel patterns skill
- Vue.js patterns skill
- Next.js patterns skill
- Kubernetes deployment skill

### ✅ v3.2 (Released)
- Feature workflow, quick-fix, and PR-ready workflow automation skills
- Core language patterns: Node.js, Python, FastAPI, Express, TypeScript, Vite, Zustand
- 7 new skills bringing total to 28 custom skills

### ✅ v3.5 (Released)
- Silent failure audit skill for detecting truthfulness gaps in status/health/detection code
- 7 mandatory checks, security patterns, environment-diversity test templates
- 1 new skill bringing total to 28 custom skills

### ✅ v3.6 (Released)
- Semgrep SAST skill with MCP plugin integration for automated security scanning
- Universal pipeline-quality skill: auto-detect stack, lint + Semgrep + tests + audit
- Universal release pipeline skill (later split into cloud and desktop variants; superseded the shared spine in v4.0.0): version bump through release for desktop and cloud
- 3 new skills bringing total to 31 custom skills
- Updated agents: cyber-sentinel, code-reviewer, qa-engineer, automated-test-scripter, devops-engineer

### ✅ v3.8 (Released)
- Content & Localization Wing (4 agents) and Business Development Wing (6 agents) added
- Humanizer skill: removes 29 AI writing patterns, voice calibration, multi-pass auditing
- 1 new skill bringing total to 32 custom skills
- Updated agents: 9 agents across Content and BD wings preload humanizer

### ✅ v4.3 (Released)
- Council of experts skill: standard way to convene a 3-5 agent review panel (independent review, cross-critique, verdict)
- 1 new skill bringing total to 34 custom skills

### ✅ v4.4 (Released)
- Release cycle skill: one release from roadmap to production, with a scope lock that refuses off-roadmap work
- 1 new skill bringing total to 35 custom skills

### ✅ v5.0 (Released)
- Role roster retired: the main session coordinates, built-in agents work with a role stated in the brief, `code-reviewer` and `cyber-sentinel` stay as report-only gates
- `council-of-experts` seats lenses instead of roster agents; no skill added or removed (35 custom skills)
- Every deploy ends with an overlap check against plugins, commands and other skills; official Anthropic skills are copied only on request
- v5.0.1: a root deploy hands another account's install to that account; macOS-safe deploy; quieter overlap report; open leftovers are kept in `KNOWN_ISSUES.md`

### ✅ v5.1 (Released)
- `release-cycle` reads `KNOWN_ISSUES.md` when a release is planned and does not finish a cycle until what stays open is recorded there (`finish --nothing-open` when nothing is)

### ✅ v5.2 (Released)
- The known issues recorded up to v5.1 are closed: the lock reads approvals strictly, the deploy scripts are hardened and tested on Linux, macOS and Windows runners, and every workflow skill records what stays open in `KNOWN_ISSUES.md`

### ✅ v5.3 (Released)
- `release-cycle` refuses `done`, `finish`, tag and deploy until tests, simplify, review and security (and mutation, for every item until v5.4.1) each have a recorded proof; only your typed `approve skip:` leaves a step out
- A deploy stops before it replaces a skill you edited on that machine (exit code 5); `--keep-local-skills` or `--replace-local-skills` decides
- macOS is no longer tested: CI runs on Linux and Windows

### ✅ v5.4 (Released as v5.4.1)
- `release-cycle` creates and keeps a `REFACTOR.md` in your project, and does not finish a cycle that changed code until it is updated
- Mutation tests are asked for only when you fix something from `KNOWN_ISSUES.md` or `REFACTOR.md`, not for every feature
- The scope lock is never silently off: without Node every edit and command is refused, and the deploy scripts warn
- Every item shows a result you can see before any review, and stops when it stands still; `approve more:` raises one limit, once (v5.4.2)

### Next
- Work down [KNOWN_ISSUES.md](KNOWN_ISSUES.md) release by release
- Agent Teams integration in skill workflows (experimental: `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`)
- Skills marketplace and community submissions
- Skill composition (skills that use other skills)
- Skill dependency management and versioning
- Agent self-modification (agents create their own skills)
- LSP server integration for enhanced code intelligence

---

## Resources

- **Agent Skills Engineering Blog**: [Equipping Agents for the Real World with Agent Skills](https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills)
- **Anthropic Skills Repository**: [github.com/anthropics/skills](https://github.com/anthropics/skills)
- **Nation of Elites Repository**: [github.com/advisely/claude-code-agents-team-nation-of-elites](https://github.com/advisely/claude-code-agents-team-nation-of-elites)
- **Contributing Guide**: [CONTRIBUTING.md](CONTRIBUTING.md)
- **Migration Guide**: [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md)

---

**Agent Skills** - Progressive Disclosure | Executable Code | Modular Expertise | Zero Context Overhead
