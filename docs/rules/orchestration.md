# Orchestration Patterns & Agent Interaction

## Delegation Model

- **Coordinator**: the main session. It plans, briefs, verifies and reports to the user.
- **Workers**: built-in agents (`general-purpose`, `Explore`) given a one-line lens in the brief, with the model passed per call.
- **Gates**: `code-reviewer` and `cyber-sentinel`, independent and report-only.
- **Skills**: 35 custom skills, loaded when the task needs them.

Briefing, model choice and fan-out rules: [delegation.md](delegation.md).

## Agent Teams (Experimental)

Agent Teams enable parallel multi-agent coordination with shared task lists and direct inter-agent messaging.

**Enable:** `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`

### When to Use Agent Teams
- **Codebase-wide reviews**: Multiple reviewers analyzing different modules simultaneously
- **Multi-stack projects**: Frontend, backend, and infrastructure agents working in parallel
- **Large-scale refactoring**: Parallel analysis and modification across multiple components
- **Comprehensive audits**: Security, performance, and accessibility checks running concurrently
- **Competing hypotheses**: Test different debugging theories in parallel

### Agent Teams vs Subagents

| Aspect | Subagents | Agent Teams |
|--------|-----------|-------------|
| **Context** | Own window; results return to parent | Own window; fully independent |
| **Communication** | Report back to coordinator only | Message each other directly |
| **Coordination** | Main agent manages all work | Shared task list with self-coordination |
| **Cost** | Lower (focused tasks) | Higher (linear scale with team size) |
| **Lifecycle** | Ephemeral (Created → Execute → Report → Terminate) | Sustained coordination |
| **Best for** | Quick focused tasks, info gathering | Complex parallel development |
| **Session resume** | Full support | Not supported (known limitation) |

### Configuration
- The coordinator may relax the default WIP limit (2 workers) for Agent Teams scenarios
- Each team member gets an isolated context window
- Results are synthesized by the coordinator into integrated output
- Start with 3-5 teammates; 5-6 tasks per teammate balances productivity vs cost
- Display modes: in-process (default) or split-panes (tmux/iTerm2 required)

### Hooks for Agent Teams
- `TeammateIdle` - Fired when a teammate has no tasks; useful for quality gates
- `TaskCreated` / `TaskCompleted` - Track task lifecycle for audit logging

### Known Limitations
- No session resumption with in-process teammates (`/resume` and `/rewind` don't restore them)
- One team per session (must clean up before starting new one)
- No nested teams (teammates can't spawn their own teams)
- Lead is fixed (can't promote teammate or transfer leadership)

## Subagent Coordination

### Nature of Subagents
Subagents are **temporary, task-specific spawns** that exist only for the duration of a specific task. Think of them as ephemeral worker processes: Created → Execute → Report → Terminate.

**Naming Convention**: Use descriptive, task-specific names:
- ✅ `subagent-search-logs-morning`, `subagent-analyze-frontend`
- ❌ `subagent-1`, `subagent-general` (too generic)

## Context Compaction Strategy

- **Trigger**: When context usage > 80%
- **Method**: Summarize into decisions, status, blockers, next steps
- **Preserve**: Critical technical details, API contracts, security findings
- **Discard**: Verbose explanations, duplicate information, resolved issues
- **API Feature (Beta)**: Anthropic offers server-side context compaction that can supplement manual compaction

## Adaptive Thinking (Opus 5.5 and later, Sonnet 5.5 and later)

**Thinking can't be turned off** on these models or on Haiku 5.5 (Anthropic, model-config page). `MAX_THINKING_TOKENS=0` still produced a thinking block on Opus 5.6 and Sonnet 5.6 (measured 2026-12-26, n=1 each).

- **Effort sets the depth**: `low` → `medium` → `high` → `xhigh` → `max`. The **default is `medium`** (Anthropic, model-config page). A saved effort level for the 5.5 models does not carry over to 5.6 (changelog 2.1.354)
- Toolkit rule: to cut thinking, lower effort first. Raise it only on measured evidence
- An agent file can set `effort:` in frontmatter. Neither shipped agent does, on purpose

## Task Budgets (Beta)

For long-running agentic loops where cost must be bounded, set a task budget via the beta header `task-budgets-2026-03-13`. This gives the model a visible countdown across thinking, tool calls, tool results, and final output — advisory, not a hard cap (`max_tokens` remains the ceiling). Minimum 20K tokens. Natural fit for `pipeline-quality`, `pipeline-full-build-cloud`/`pipeline-full-build-desktop`, and long loops driven from the main session. Skip when quality matters more than speed.

## Recurring Tasks (`/loop`)

`/loop` is a Claude Code **session-level scheduler**: give it a prompt and a cadence, and it re-fires that prompt on every tick as if you had typed it, against the current project context. It is a different axis from Agent Teams and Dynamic Workflows — those parallelize work *within* one task; `/loop` repeats one task *across time*.

**Syntax & behavior**
- `/loop 5m <prompt-or-slash-command>` — run every 5 minutes (interval may lead or trail; e.g. `<prompt> every 2h`).
- `/loop <prompt>` with **no interval** — Claude **self-paces**, deciding when to run again based on what it's watching.
- **Session-scoped** — the loop lives in the current conversation and stops when you start a new one.
- **Auto-expiry** — recurring tasks run up to 7 days, fire one final time, then delete themselves (a safety bound so a forgotten loop can't burn credits indefinitely).

**When to reach for `/loop` vs. alternatives**
| Need | Use |
|------|-----|
| Repeat one task on a cadence within a live session | `/loop` |
| Run something on a cron schedule across sessions / when you're away | `/schedule` (cloud routines) |
| Parallelize independent subtasks of one job | Subagents / Agent Teams |
| Fan out a large decomposable task once | Dynamic Workflows |

**Coordinator guidance**
- The coordinator can hand a monitoring brief to `/loop` (e.g. *"every 15m, check SLO burn and tell me if error budget < 20%"*) instead of holding an agent open.
- Keep loop prompts **idempotent and bounded** — each tick should do one check + one conditional action, not open-ended work, so cost stays predictable across the 7-day window.
- Pair with **Task Budgets** when a loop drives heavy agentic work per tick.
- **Don't mistake a report for completion.** A tick that ends with open checklist items and no stated blocker is re-prompted with those items by name, at most 2–3 times, so a stuck tick surfaces instead of looping.

**Example recurring jobs:**

| Job |
|-----|
| Poll model drift / inference health; alert on threshold breach |
| Watch SLO burn rate, error budgets, open incidents |
| Re-check dashboards / alert rules; surface anomalies |
| Watch a deploy or CI run to green, then report |
| Re-score account health on a cadence; flag churn risk |
| Refresh pipeline forecast; flag stalled deals |
| Advance nurture sequences; re-score new leads |
| Monitor competitor moves / market news |
| Run content-calendar cadence; check campaign metrics |

## Opus 5.6 Steering Notes

Anthropic's source is the [Opus 5.6 prompting page](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6). It says Claude Code builds its own prompts, so its snippets don't need adding to Claude Code itself.

- **Unfinished work** — it sometimes "leaves work unfinished out of caution" (Anthropic, 5.6 page). Toolkit rule: keep a checklist, treat a final message as a *report*, re-prompt open items by name (at most 2–3 times), and wait for background work. Keep confirmation for destructive actions
- **Reasoning** — a prompt asking it to write its reasoning in the response can be refused, `reasoning_extraction` (Anthropic, 5.6 page; refusal measured 2026-12-26, n=1). Never ask an agent for it

Toolkit rules for briefs (ours, not claims about the model):

- Keep the caps in *Delegation Discipline* below
- State scope, length and requirements explicitly
- Don't add "double-check" or extra verification stages without a measured need
- Across email, docs, sheets and CRM, open every source that could bear on the task first, including unnamed ones

### Delegation Discipline

Each subagent re-establishes context, re-explores, reports back, and the coordinator re-reads the report. That overhead compounds. Bound it (toolkit rule):

- **Delegate** genuinely independent, sizeable tracks — wide multi-file investigations, unrelated modules
- **Don't delegate** work completable in a handful of tool calls, and **never delegate verification** — that belongs in the main agent loop
- Prefer one subagent over several; if the task fits one, use one. A deterministic ceiling is the reliable lever
- Brief precisely the first time; commit to the delegation instead of re-deriving its findings
- Launch parallel agents in a **single message with multiple tool uses** so they actually run concurrently

## Sonnet 5.6 Steering Notes

From Claude Code **v2.1.354** `sonnet` resolves to `claude-sonnet-5-6` on the Anthropic API (Anthropic; measured 2026-12-26). Default effort is `medium`. Opus is exactly 2× Sonnet per token ($4/$20 vs $2/$10).

- **Tier routing** (toolkit rule) — well-scoped execution goes to `sonnet`, open-ended judgment to `opus`. Choose per call: [delegation.md](delegation.md) → *Model Per Call*. `opusplan` is a valid session mode

Behaviour, from the [Sonnet 5.6 prompting page](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6) (Anthropic, 5.6 page):

- **Questions** — may stop to ask more often than wanted. For unattended work, add: *"Keep working until everything the user asked for is done, and only stop to ask when you can't go on without the user or before a risky step."*
- **Unasked changes** — "also sometimes makes changes or sends messages that the user didn't ask for". Add: *"When the work the user asked for is done and checked, stop and report. Don't add features, tests, files, docs or refactors that weren't asked for. If you think one would help, mention it at the end instead of doing it."* The page says this line helped less on coding tasks
- **Skipped small fixes** — add: *"Make the smallest change that fully does what the user asked"*, and test it
- **Thin final reports** — they "sometimes leave out important details". Add: *"Report every change, and anything that failed, was assumed, or was not read or tested."*
- **Long tasks** — it can fill the context window and stop without a final message. Keep briefs bounded
- **Cost** — works more thoroughly than 5.5, around 10 percent more at default levels in Claude Code
- **Low effort** — uses fewer tokens and checks its work less. For a `low` coding brief, add (not to agent files): *"When you change code that can be run, built, or type-checked, run a real check that exercises the change before reporting it done: the project's tests, type-checker, or build, or the changed command itself. A syntax-only check, or a check command that failed to start, does not count; if all that is missing is the project's declared dependencies, install them with its own package manager and lockfile (e.g. npm install, pip install -r requirements.txt), never via sudo or the system package manager, unless told not to. Only if no real check can run here, say which one you did not run and why instead of reporting the change as done."*

On two small one-function tasks it did not stop to ask, created only the requested file, and said it had not run the code (measured 2026-12-26, n=2). Long tasks were not measured.

- **Third-party providers** — the `sonnet` alias does **not** move there: Claude Platform on AWS stays on Sonnet 4.6, Bedrock / Vertex / Foundry on Sonnet 4.5. Pin with `ANTHROPIC_DEFAULT_SONNET_MODEL=claude-sonnet-5-6` (Vertex, Foundry, Claude Platform on AWS) or `global.anthropic.claude-sonnet-5-6` (Bedrock)
- **Haiku** — per-invocation only, never in frontmatter; see *Haiku 5.5 per-invocation* below

### Haiku 5.5 per-invocation

`haiku` resolves to Claude Haiku 5.5 from v2.1.293 (Anthropic API). Pass `model: haiku` on the Agent call; it overrides frontmatter. At its launch it was 20x cheaper per token than Sonnet 5.5 (at ≤100K-token prompts) but scored 39.2 vs 70.6 on Terminal-Bench, so use it only for narrow, high-volume work:

1. **Read-only sweeps** (find files, map usages, inventory): the tool set must exclude Write/Edit (use `Explore`).
2. **Digests** of logs, CI output, transcripts, and diffs, including compaction-style handoffs to a Sonnet/Opus lead.
3. **Bulk extraction or classification** against a fixed schema (tagging tickets or leads, pulling fields, routing).
4. **Council fact-gathering pre-reads.** Opinions, critique, and verdict stay on the members' own models.
5. **Never** for anything that edits files, runs mutating commands, writes customer-facing text, or makes a security or architecture call. A decision fed by Haiku output belongs to a Sonnet/Opus agent.
6. **Third-party providers:** pin `ANTHROPIC_DEFAULT_HAIKU_MODEL=claude-haiku-5-5` (Bedrock `anthropic.claude-haiku-5-5`), otherwise `haiku` is Haiku 4.5.

No agent file sets `model: haiku`. To convene a panel of experts, use the `council-of-experts` skill (`skills/council-of-experts/SKILL.md`), the standard way to run one.

## Claude Code Harness Changes (2.1.181 – 2.1.354)

The harness itself changed substantially alongside the model. These affect how delegation runs, independent of any agent file:

| Change | Impact here |
|--------|---------------------|
| **Subagents run in the background by default** | The coordinator keeps working while they run and is notified on completion. The 2-agent WIP limit is now about *attention*, not blocking |
| **Nested subagents to depth 3** (was 1) | A spawned subagent can itself delegate. Configurable via `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` — combined with eager delegation, this is the setting to lower if fan-out runs away |
| **Per-session subagent cap: 200** | `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` |
| **Concurrent subagent cap: 20** | `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` — the practical ceiling for coordinator fan-out |
| **`/subtask`** | Spawns an in-session subagent (took over the old `/fork` subagent behavior) |
| **`/fork`** | Now copies the conversation into a new **background session** |
| **`/code-review` runs as a background subagent** | Review work no longer fills the main conversation — complements `pipeline-quality`'s review pass (steps 10-11) |
| **`claude agents` view + `Notification` hook** | Fires on `agent_needs_input` / `agent_completed`. Background agents can commit, push, and open a draft PR when finished |
| **Subagents inherit session thinking config** | Effort/thinking set once at session level now propagates |
| **Sandbox settings** | `sandbox.network.strictAllowlist`, `sandbox.filesystem.disabled`, `sandbox.credentials`, `sandbox.allowAppleEvents` — relevant to `cyber-sentinel` and deploy work |
| **Permission mode rename** | "default" → **"Manual"** across CLI, VS Code, and JetBrains. The `permissionMode: default` frontmatter value is unchanged |
| **Opus 5.5 is the default model (2.1.280)** | On every plan, Pro and Team Standard included. `opus` resolves to Opus 5.5 except on Microsoft Foundry (still Opus 4.6; set `ANTHROPIC_DEFAULT_OPUS_MODEL`). Effort starts at `medium` and is not carried over from Opus 5 |
| **Thinking can't be turned off on Opus 5.5 and later, Sonnet 5.5 and later** (also Haiku 5.5 and Fable) | Set depth with the effort level or `effort:` frontmatter. `MAX_THINKING_TOKENS=0` did not turn it off on Opus 5.6 or Sonnet 5.6 (measured 2026-12-26, n=1 each) |
| **Sonnet 5.5 behind `sonnet` (2.1.284)** | Anthropic API only; pin third-party providers with `ANTHROPIC_DEFAULT_SONNET_MODEL`. `CLAUDE_CODE_SUBAGENT_MODEL` covers agents without an explicit `model:`; frontmatter wins unless `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is set |
| **Haiku 5.5 behind `haiku` (2.1.293)** | Anthropic API only; the alias stays Haiku 4.5 on Bedrock, Vertex, Foundry, and Claude Platform on AWS unless `ANTHROPIC_DEFAULT_HAIKU_MODEL` is pinned. Used per invocation only (see above) |
| **Opus 5.6 and Sonnet 5.6 behind `opus` / `sonnet` (2.1.354)** | Anthropic API. Enterprise has them off until an admin turns them on; the Claude apps gateway stays on 5.5. Saved 5.5 effort and auto-compact settings do not carry over |
| **Skill frontmatter tolerance** | `display-name`, `default-enabled`, `fallback`, `metadata.*` accept kebab-case, snake_case, **and** camelCase; a malformed `SKILL.md` now loads with empty metadata instead of failing outright |

## Dynamic Workflows

Claude plans a task, then spins up parallel subagents in a single session, with each subagent's output verified before it is reported back. This scales the coordinator/worker pattern beyond the 2-agent WIP limit for large, decomposable tasks — repo-wide audits, large-scale migrations, broad multi-file refactors.

**Size guideline (2.1.219):** workflows now default to **medium — aim for fewer than 15 agents**. Change it via the `workflowSizeGuideline` settings key or *Dynamic workflow size* in `/config`. Given eager delegation on Opus 5 and 5.5, treat the medium default as the right starting point rather than a limit to raise reflexively. Opus 5.5's long-run strength shows on exactly these tasks, and a time budget in the brief tends to speed them up more than a bigger team does.

The `pipeline-quality` / `pipeline-full-build-cloud` / `pipeline-full-build-desktop` skills are natural beneficiaries. Decompose explicitly, keep subagent tasks independent, and rely on the built-in verification of returned outputs — **do not add your own verification stage on top**. The model already self-verifies.

## Subagent Advanced Features

### maxTurns
Limit the number of agentic turns a subagent can take before stopping. Use for cost control and preventing runaway agents:
```yaml
maxTurns: 20  # Cap at 20 tool-use turns
```

### Worktree Isolation
Subagents can work in isolated git worktrees for parallel development:
```yaml
isolation: worktree  # Creates temporary git worktree
```
Worktrees are auto-cleaned if the agent makes no changes; if changes are made, the worktree path and branch are returned.

### MCP Elicitation
MCP servers can now request user input during tool calls. Claude Code pauses the workflow to gather information, then resumes. Hook events: `Elicitation`, `ElicitationResult`.

### Hook `if` Field (v2.1.85+)
Fine-grained hook filtering using permission-rule syntax:
```json
{
  "event": "PreToolUse",
  "matcher": "Edit|Write",
  "if": "path matches 'src/core/**'",
  "type": "command",
  "command": "echo 'Editing core module'"
}
```

### LSP Servers in Plugins
Plugins now support `.lsp.json` for Language Server Protocol integrations, providing enhanced code intelligence (completions, diagnostics, go-to-definition) scoped to specific plugins.

## Official Plugin Integrations

**MCP connectors (v3.7.0).** Deploy scripts auto-detect and offer to configure official Anthropic connector plugins from the auto-available `claude-plugins-official` marketplace: GitHub, GitLab, Slack, Atlassian (Jira & Confluence ship as one `atlassian` plugin), Linear, Figma, Sentry, Vercel, Firebase, Supabase, Notion, Asana.

| Plugin | Used for | Category |
|--------|----------|----------|
| GitHub | Repositories, pull requests, issues | Development |
| Slack | Team messaging and client communication | Communication |
| Atlassian (Jira) | Issues and sprint tracking | Project Management |
| Figma | Design files | Design |
| Sentry | Error and performance monitoring | Monitoring |
| Vercel | Web deployments | Deployment |
| Firebase | Backend services | Backend |
| Supabase | Postgres database and backend | Database |
| Notion | Docs, specs, proposals | Documentation |
| Linear | Issues and pipeline tracking | Project Management |
| Atlassian (Confluence) | Team documentation | Documentation |
| Asana | Portfolio and task tracking | Project Management |

Use `/plugin install <name>@claude-plugins-official` or the deploy script's interactive plugin setup. The `claude-plugins-official` marketplace is available by default — no `marketplace add` needed. Jira and Confluence both ship in the single `atlassian` plugin (`/plugin install atlassian@claude-plugins-official`).

**First-party dev-workflow & tooling plugins (v3.12.0).** The official marketplace has since grown well beyond connectors; these complement the workforce and are recommended alongside it:

- **Code workflow** — `feature-dev` (guided feature development), `code-review`, `code-simplifier`, `pr-review-toolkit`, `code-modernization`, `commit-commands`.
- **Security & quality** — `security-guidance` (secure-by-default library guidance), `hookify` (turn repeated instructions into hooks).
- **Authoring & extensibility** — `skill-creator`, `plugin-dev`, `agent-sdk-dev`, `mcp-server-dev`, `claude-md-management`, `frontend-design`, `playground`, `session-report`, `claude-code-setup`.
- **Language servers (LSP)** — first-party LSP plugins ship for TypeScript, Pyright, gopls, rust-analyzer, clangd, jdtls, kotlin, swift, php, ruby, lua, and C# — load via a plugin's `.lsp.json` (see the LSP note above).
- **Output styles** — `learning-output-style`, `explanatory-output-style`.

The deploy scripts end with an overlap check that names any installed plugin, unless `settings.json` disables it, shipping a skill, command or agent with the same *name* as one deployed here; a same-purpose plugin under a different name is not flagged. These overlap intentionally with Nation of Elites' own skills (e.g. `code-review`/`code-simplifier` vs. the review pass inside `pipeline-quality`, `feature-dev` vs. `feature-workflow`): the marketplace skills stay the curated path; the official plugins are drop-in alternatives when a lighter, single-purpose tool is preferred.

## Claude Cowork (Research Preview)

**Claude Cowork** is Anthropic's agentic surface for non-technical work — built on the Claude Code engine but aimed at project managers, operations leads, and department heads rather than developers. It launched as a macOS desktop app in January 2026 and expanded to **web and mobile for Max subscribers** in July 2026, running in an isolated cloud environment so work continues after you close your laptop and resumes from any surface.

**Why this matters here: Cowork loads plugins, and plugins carry agents.** Nation of Elites installs into Cowork the same way it installs into Claude Code — the marketplace entry and `plugin.json` are unchanged.

### Component support by surface

| Component | Claude Code (CLI/Desktop/IDE) | Cowork | Claude Desktop & web chat |
|-----------|------|--------|---------------------------|
| Skills | ✅ | ✅ | ✅ |
| Slash commands | ✅ | ✅ | ✅ |
| MCP connectors | ✅ | ✅ (via Anthropic's cloud) | ✅ |
| **Sub-agents** | ✅ | ✅ | ❌ greyed out |
| **Hooks** | ✅ | ✅ | ❌ greyed out |

Sub-agents and hooks are the two components that **run only in Cowork and Claude Code**, never in plain chat. The two gate agents (`code-reviewer`, `cyber-sentinel`) and hooks therefore need Claude Code or Cowork; the 35 skills run on every surface, as do slash commands.

### Installing into Cowork

*Customize → Plugins → Personal plugins → **+** → Add marketplace*, then point at this repo's git URL. Anthropic-curated marketplaces (Knowledge Work, Financial Services, Legal) can be added the same way. Custom plugin files can also be uploaded directly on Desktop and in Cowork.

### Cowork-specific constraints

- **Connectors egress through Anthropic's cloud, not your local network.** A custom MCP connector must be reachable from Anthropic's public IP ranges — an internal-only service that works from the CLI will not work in Cowork
- **Plugins are saved locally per machine.** Org-wide sharing and private marketplaces are announced but not yet shipped; treat per-seat install as the current distribution model
- **Enterprise admin controls** may restrict available plugins or disable local MCP servers entirely
- Cowork ships **built-in** `pdf`, `docx`, `pptx`, `xlsx`, and `canvas-design` skills that load automatically. Do not duplicate them — lean on these for file production and reserve custom skills for judgment (e.g. `humanizer`)
- Cowork parallelizes across sub-agents natively; the delegation cap above still applies
