# Contributing to Nation of Elites

Thank you for your interest in contributing to the Nation of Elites! This document provides guidelines and instructions for contributing to this project.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [How Can I Contribute?](#how-can-i-contribute)
- [Getting Started](#getting-started)
- [Development Workflow](#development-workflow)
- [Adding an Agent (Rare)](#adding-an-agent-rare)
- [Skills Development Guidelines](#skills-development-guidelines)
- [Testing Your Changes](#testing-your-changes)
- [Submitting Changes](#submitting-changes)
- [Style Guide](#style-guide)

## Code of Conduct

This project follows a simple code of conduct:

- **Be respectful** and constructive in discussions
- **Be patient** with newcomers and those learning
- **Be collaborative** and help others improve
- **Be professional** in all communications

## How Can I Contribute?

### Reporting Bugs

Before creating bug reports, please check existing issues. When you create a bug report, include:

- **Clear title** and description
- **Steps to reproduce** the issue
- **Expected behavior** vs actual behavior
- **Claude Code version** (`claude --version`)
- **Operating system** and version
- **Any error messages** or logs

A vulnerability is not a bug report: report it privately as [SECURITY.md](SECURITY.md) says.

### Suggesting Enhancements

Enhancement suggestions are welcome! Please include:

- **Clear use case** - Why is this enhancement needed?
- **Detailed description** - What should it do?
- **Examples** - How would it work?
- **Fit** - Is this a skill, a lens line, or (rarely) an agent?

### Contributing Code

Types of code contributions:

1. **New Skills** - Create procedural knowledge packages
2. **Skill Improvements** - Enhance existing skills with new patterns
3. **Gate Agent Improvements** - Refine the two review agents
4. **Bug Fixes** - Fix issues in agent/skill logic or documentation
5. **Documentation** - Improve guides, examples, or clarity
6. **Testing** - Add validation scripts or test scenarios

## Getting Started

### Fork and Clone

```bash
# Fork the repository on GitHub
# Then clone your fork
git clone https://github.com/YOUR-USERNAME/claude-code-agents-team-nation-of-elites.git
cd claude-code-agents-team-nation-of-elites

# Add upstream remote
git remote add upstream https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
```

### Local Development Setup

```bash
# Install locally for testing
bash scripts/deploy_agents.sh

# Or load it as a plugin straight from your clone, without installing
claude --plugin-dir /path/to/your/local/repo
```

### Keep Your Fork Updated

```bash
# Fetch upstream changes
git fetch upstream

# Merge upstream/main into your local main
git checkout main
git merge upstream/main

# Push to your fork
git push origin main
```

## Development Workflow

### Create a Feature Branch

```bash
# Create and switch to a new branch
git checkout -b feature/your-feature-name

# Examples:
# git checkout -b feature/add-rust-patterns-skill
# git checkout -b fix/scope-lock-path-handling
# git checkout -b docs/update-installation-guide
```

### Make Your Changes

1. Make your code changes
2. Test locally (see Testing section)
3. Update documentation if needed
4. Commit with clear messages

### Commit Messages

Use clear, descriptive commit messages:

```bash
# Good commit messages
git commit -m "feat: add Rust patterns skill"
git commit -m "fix: correct the severity scale in code-reviewer"
git commit -m "docs: update installation guide for Windows users"

# Use conventional commits format
# feat: new feature
# fix: bug fix
# docs: documentation changes
# refactor: code refactoring
# test: testing changes
# chore: maintenance tasks
```

## Adding an Agent (Rare)

An agent file is justified only when the work needs something a brief cannot set: a tool restriction, `memory`, `permissionMode`, `hooks`, or scoped `mcpServers`.

Expertise alone does not qualify. Put it in a skill, or add a lens line to [panels.md](skills/council-of-experts/panels.md). See [delegation.md](docs/rules/delegation.md) for the model and [standards.md](docs/rules/standards.md) for the frontmatter and file format.

## Skills Development Guidelines

### What are Skills?

Skills are procedural knowledge packages that extend Claude's capabilities through progressive disclosure. Unlike agents (who perform work), skills provide the knowledge and tools used to do that work better.

### When to Create a Skill vs Agent

**Create a Skill when:**
- Providing procedural knowledge (how-to guides, checklists, patterns)
- Bundling executable code for deterministic operations
- Offering framework-specific best practices
- Creating reusable templates or workflows
- Need context efficiency (progressive disclosure)

**Create an Agent only when:**
- The work needs a tool restriction, `memory`, `permissionMode`, `hooks`, or scoped `mcpServers` (see [Adding an Agent](#adding-an-agent-rare))

**Example:**
- **Skill**: `django-patterns` (the Django knowledge)
- **Lens**: "You work as a senior Django developer" (one line in the brief; no file)

### Skill Structure

All skills must follow this structure:

```markdown
---
name: skill-name
description: Clear, concise description of what the skill provides
---

# Skill Title

## When to Use This Skill
- Scenario 1
- Scenario 2
- ...

## Core Instructions
Main procedural knowledge, patterns, and guidance

## Additional Resources (Optional)
References to bundled files:
- See [advanced-patterns.md](advanced-patterns.md) for advanced use cases
- See [templates/](templates/) for code templates
```

### Progressive Disclosure Levels

Structure your skill for efficient loading:

**Level 1: Metadata (Always Loaded)**
```yaml
---
name: django-patterns
description: Django best practices, ORM optimization, and REST API patterns
---
```

**Level 2: Core Instructions (Loaded When Relevant)**
```markdown
# Django Development Patterns

## When to Use This Skill
- Building Django REST API backends
- Implementing authentication
- Database optimization with Django ORM

## Core Patterns
### API View Architecture
Use Django REST Framework's class-based views...

### Authentication Strategy
Recommended stack: djangorestframework-simplejwt...
```

**Level 3: Additional Resources (On-Demand)**
```markdown
## Additional Resources
See [security.md](security.md) for Django security hardening checklist.
See [templates/](templates/) for project scaffolding templates.
```

### Skill Naming Conventions

- **Skill name**: `skill-name` (lowercase, hyphenated)
- **Directory**: `skills/skill-name/`
- **Main file**: `skills/skill-name/SKILL.md`
- **Resources**: `skills/skill-name/additional-files.md`

Example:
```
skills/
└── django-patterns/
    ├── SKILL.md              # Main skill file
    ├── security.md           # Additional resource
    ├── templates/            # Code templates
    │   ├── api_view.py
    │   └── serializer.py
    └── scripts/              # Executable scripts
        └── scaffold.py
```

### Bundling Executable Code

Skills can include Python/JavaScript code for deterministic operations:

**Why Use Executable Code:**
- More efficient than token generation for sorting, calculations, parsing
- Deterministic and repeatable
- Can leverage standard libraries
- Doesn't load into context until executed

**Example Structure:**
```
skills/pdf-processor/
├── SKILL.md                  # Instructions
├── scripts/
│   ├── extract_forms.py      # Extract PDF form fields
│   ├── merge_pdfs.py         # Merge multiple PDFs
│   └── requirements.txt      # Python dependencies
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

### Skill Categories

Place skills in appropriate categories:

- **Framework Patterns**: `react-patterns`, `django-patterns`, `laravel-patterns`, `nextjs-patterns`, `vue-patterns`
- **Security**: `security-audit`, `semgrep-sast`, `silent-failure-audit`
- **DevOps**: `github-actions`, `kubernetes-deployment`, `terraform-patterns`
- **Pipelines**: `pipeline-quality`, `pipeline-full-build-cloud`, `pipeline-full-build-desktop`
- **Testing**: `pytest-patterns`
- **Language Patterns**: `python-patterns`, `typescript-patterns`, `go-patterns`, `java-patterns`

### Testing Skills

```bash
# Add skill to local installation
mkdir -p ~/.claude/skills/your-skill-name
cp -r skills/your-skill-name/* ~/.claude/skills/your-skill-name/

# Test with a matching task
claude "Build a Django REST API with authentication"
# Should load the django-patterns skill

# Verify skill loading in Claude's response
# Look for references to your skill's patterns and guidance
```

### Skill Validation Checklist

Before submitting:

- [ ] Skill follows the standard structure (YAML frontmatter + sections)
- [ ] Name and description are clear and concise
- [ ] Progressive disclosure is properly structured (3 levels)
- [ ] Executable code (if any) is in `scripts/` subdirectory
- [ ] Documentation specifies when to use the skill
- [ ] Additional resources are clearly referenced
- [ ] No security vulnerabilities in bundled code
- [ ] Tested locally on a matching task
- [ ] `README.md` and `SKILLS.md` list the skill, and the skill count is updated wherever the check below names it
- [ ] `bash scripts/gen-published-skills.sh` was run after the last edit under `skills/` and `scripts/published-skills.txt` is committed (CI fails when it is out of date)
- [ ] `bash scripts/check-version-consistency.sh` prints `PASS`

## Testing Your Changes

### Local Testing

```bash
# Deploy your changes locally
bash scripts/deploy_agents.sh

# Or for plugin testing, load it straight from your clone
claude --plugin-dir /path/to/your/local/repo
```

### Automated Checks

Run the ones your change touches before you open a pull request:

```bash
# Always: version and skill counts agree across README, CLAUDE.md and both manifests
bash scripts/check-version-consistency.sh

# After any edit under skills/: regenerate the fingerprints the deploy scripts use, then commit the file
bash scripts/gen-published-skills.sh

# After a change to a deploy script (several minutes; uses throwaway directories)
bash scripts/test-deploy.sh          # Windows: scripts\test-deploy.ps1

# After a change to the release-cycle lock or scripts/mutation-check.mjs
npm ci --ignore-scripts && npm test
```

The `tests` workflow runs the same suites on Linux and Windows when a change to a script, a skill or a test is pushed to this repository. It does not start for a pull request from a fork, so run the checks yourself. macOS is not tested.

### Manual Testing

Test your change in real scenarios:

```bash
# Test a skill by name
claude "/skill-name [task]"

# Test automatic skill loading
claude "[Describe a task that should load your skill]"

# Test a gate agent
claude "Use agent-name to review this diff"
```

### Validation Checklist

Before submitting:

- [ ] A new agent meets the bar in [Adding an Agent](#adding-an-agent-rare)
- [ ] Agent frontmatter and tools follow [standards.md](docs/rules/standards.md)
- [ ] Documentation is clear and complete
- [ ] Names follow conventions
- [ ] No typos or grammatical errors
- [ ] Tested locally and works as expected

## Submitting Changes

### Create a Pull Request

1. Push your branch to your fork:
   ```bash
   git push origin feature/your-feature-name
   ```

2. Go to the original repository on GitHub

3. Click "New Pull Request"

4. Select your fork and branch

5. Describe the change in the pull request:
   - **Title**: Clear, descriptive summary
   - **Description**: What does this PR do?
   - **Motivation**: Why is this change needed?
   - **Testing**: How did you test it?
   - **Related Issues**: Link any related issues

### PR Review Process

1. **Automated Checks**: run the ones in [Testing Your Changes](#testing-your-changes) yourself; the `tests` workflow starts on a push to this repository, not on a pull request from a fork, and runs again once your change is pushed here
2. **Code Review**: Maintainer reviews your changes
3. **Feedback**: Address any requested changes
4. **Approval**: Once approved, PR will be merged
5. **Release**: Changes included in next release

### After Your PR is Merged

1. Pull the latest changes:
   ```bash
   git checkout main
   git pull upstream main
   ```

2. Delete your feature branch:
   ```bash
   git branch -d feature/your-feature-name
   git push origin --delete feature/your-feature-name
   ```

3. Update your fork:
   ```bash
   git push origin main
   ```

## Style Guide

### Markdown Formatting

- Use **bold** for emphasis
- Use `code` for agent names, commands, file names
- Use code blocks with language tags:
  ```bash
  # Shell commands
  ```
  ```yaml
  # YAML frontmatter
  ```

### Writing Style

- **Be concise** - Clear and to the point
- **Be specific** - Avoid vague descriptions
- **Be actionable** - Provide concrete steps/examples
- **Be consistent** - Follow existing patterns

### Documentation

When updating documentation:

- Keep language simple and accessible
- Provide examples for complex concepts
- Update all affected files (README, CLAUDE.md, etc.)
- Verify all links work
- Check formatting renders correctly

## Questions?

- **Documentation**: Check [README.md](README.md) and [CLAUDE.md](CLAUDE.md)
- **Migration**: See [MIGRATION_GUIDE.md](MIGRATION_GUIDE.md)
- **Issues**: Browse or create [GitHub Issues](https://github.com/advisely/claude-code-agents-team-nation-of-elites/issues)
- **Discussions**: Join [GitHub Discussions](https://github.com/advisely/claude-code-agents-team-nation-of-elites/discussions)

## Recognition

Contributors are recognized in:

- Git commit history
- Release notes (for significant contributions)
- Special thanks in documentation (for major features)

Thank you for contributing to Nation of Elites! Your contributions help make AI-assisted development more powerful and accessible for everyone.
