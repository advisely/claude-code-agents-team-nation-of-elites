# Standards Compliance & Agent Format

## Claude Code CLI Alignment

This multi-agent system follows these key principles:

- **Agent Metadata** - All agents include proper name, description, and tools configuration
- **Context Awareness** - Agents have a defined job: an independent, report-only gate
- **Delegation Patterns** - The coordinator briefs workers and gates (see [delegation.md](delegation.md))
- **Tool Integration** - Proper use of Claude Code CLI tools (Read, Grep, Glob, Bash, Write, Edit)

## Compliant Agent Structure (Mar 2026 Official Spec)

The repo ships two agents, `code-reviewer` and `cyber-sentinel`. A new agent file is justified only when the work needs something a brief cannot set (see [delegation.md](delegation.md) → *When a New Agent File Is Justified*).

```yaml
---
# Required fields
name: agent-name-kebab-case
description: Action verb + domain + when to use. Claude uses this for auto-delegation.

# Tool access (optional - inherits all if omitted)
tools: Read, Grep, Glob, Bash, Write, Edit
# disallowedTools: Write, Edit  # Alternative: blocklist pattern

# Model selection (optional - default: inherit)
model: sonnet  # alias: opus | sonnet, never a version number. What each resolves to: sdk-compliance.md. (haiku is per-invocation only, never in frontmatter.)

# Permission mode (optional - default: default)
permissionMode: acceptEdits  # default | acceptEdits | dontAsk | plan

# Persistent memory (optional)
memory: project  # user (cross-project) | project (git-tracked) | local (git-ignored)

# Skills preloading (optional)
skills: [skill-name-1, skill-name-2]

# Advanced (optional)
maxTurns: 20             # Cap agentic turns for cost control
background: false        # Run as background task
isolation: worktree      # Git worktree isolation for parallel dev
effort: medium           # low | medium | high | xhigh | max — usually omit: Claude Code's default is medium (per-model notes: sdk-compliance.md)

# MCP servers scoped to this agent (optional)
mcpServers:
  my-server:
    command: "node"
    args: ["server.js"]

# Lifecycle hooks (optional)
hooks:
  PostToolUse:
    - matcher: "Edit|Write"
      hooks:
        - type: command
          command: "./scripts/lint.sh"
  PreToolUse:
    - matcher: "Bash"
      if: "command contains 'rm -rf'"
      hooks:
        - type: command
          command: "echo 'Blocked destructive command' >&2; exit 2"
---

# Agent Title
Mission, Workflow, Output Format, Heuristics
```

### Field Priority Guidelines

| Field | When to Add |
|-------|-------------|
| `memory: project` | Agents that benefit from cross-session learning (reviewers, gates) |
| `skills: [...]` | Agents that need a skill in context from the first turn |
| `permissionMode: acceptEdits` | Code-writing agents |
| `permissionMode: plan` | Read-only research/analysis agents |
| `model: sonnet` | Well-scoped execution and fast read-only work. On Bedrock, Vertex, Foundry, and Claude Platform on AWS the alias does not move, so pin `ANTHROPIC_DEFAULT_SONNET_MODEL` |
| `model: opus` | Judgment, architecture, security and code review. Both shipped gates use it — see [sdk-compliance.md](sdk-compliance.md) |
| `model: haiku` | Not in frontmatter; per-invocation only (see [sdk-compliance.md](sdk-compliance.md)). Pass `model: haiku` on the Agent call for read-only sweeps, digests, and bulk extraction. No `effort:` frontmatter either, without measured evidence |
| `maxTurns: N` | Agents with potentially unbounded loops (cost control) |
| `isolation: worktree` | Agents doing parallel implementation work |
| `mcpServers: {...}` | Agents needing scoped MCP server access |
| `effort: <level>` | Usually **omit**. `opus` and `sonnet` agents then run at the Claude Code default, `medium`. Effort levels do not mean the same amount of thinking from one model to the next (comparisons by model: [sdk-compliance.md](sdk-compliance.md) → *Effort Levels*). Set it only on measured evidence: `low` for routine or latency-sensitive agents, `xhigh`/`max` only where evals show a gain |

## Modular Rule Files (Best Practice)

Per Anthropic's latest guidance, rule files should be:
- **Short and focused on a single domain** (aim for 50-100 lines; `orchestration.md` and `sdk-compliance.md` are well over that)
- **Loaded on-demand** based on task context (not all at once)
- **Version controlled** alongside agent definitions
- This prevents context bloat and reduces hallucination risk

## Strict Tool Use

For production agents, add `strict: true` to tool definitions:
```json
{
  "name": "tool_name",
  "strict": true,
  "input_schema": { ... }
}
```
This guarantees schema conformance — no type mismatches or missing fields.

## SDK Migration Notes (SDK Users Only)

The Claude Code harness handles model-specific request changes automatically. They matter only when calling the Messages API directly: thinking that can't be disabled, forced `tool_choice` being rejected, thinking blocks tied to a model and an unchanged history, the computer-use toolset, effort defaults, refusal categories, advisor pairings and prices. They name model versions, so they are kept in one place: the breaking-change sections of [sdk-compliance.md](sdk-compliance.md).

### Prompt-Authoring Notes for Agent Files

What belongs in an agent's Markdown body (observed on the models named in [sdk-compliance.md](sdk-compliance.md); re-test a line when an alias moves):

- **Do not instruct agents to verify their own work** The model self-verifies, and "add a final verification step" or "double-check before responding" produced over-verification. Re-test before re-adding any.
- **Do not instruct agents to delegate more.** Where an agent fans out, state a **ceiling** instead (see [orchestration.md](orchestration.md) → *Delegation Discipline*).
- **Never ask an agent to write out its internal reasoning.** The model can decline that as `reasoning_extraction`.
- **Drop "think carefully / step by step" lines.** Effort decides thinking depth. Such lines add latency without a clear quality gain.
- **Name concrete anti-patterns rather than vague ones.** Specific lists worked better (observed on one model, named in sdk-compliance.md): ("no cream backgrounds, no pill buttons") over general ones ("avoid a generic look").
- **Agents working across connected apps** (CRM, email, docs) should explore relevant sources before acting.

Conciseness, deliverable length, and scope discipline are still worth *adding*. Re-test how much of that steering an agent still needs when an alias moves to a new model.
