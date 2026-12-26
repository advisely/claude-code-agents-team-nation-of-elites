<#
.SYNOPSIS
    Nation of Elites - Agents Deployment Script for Windows

.DESCRIPTION
    End-to-end: clone/pull > sanitize > deploy > validate
    Windows-native equivalent of deploy_agents.sh

.PARAMETER RepoUrl
    Git repository URL. Default: https://github.com/advisely/claude-code-agents-team-nation-of-elites.git

.PARAMETER RepoDir
    Local cache directory for the cloned repo. Default: $env:TEMP\nation-of-elites

.PARAMETER ClaudeDirOverride
    Explicit Claude install to deploy to. Always wins. Use this on machines with
    more than one account, or when running elevated as a different user.
    Precedence: -ClaudeDirOverride, then $env:CLAUDE_CONFIG_DIR, then
    $env:USERPROFILE\.claude.

.PARAMETER AllHomes
    Deploy to every Claude install on this machine that has real Claude history.

.PARAMETER ListHomes
    List every Claude install found and when each was last actually used, then
    exit without deploying. Use this first when unsure which install is live -
    deploying to a dormant one succeeds silently and changes nothing you see.

.PARAMETER ForceWipe
    Force-refresh deployed content: removes only the agents and skills THIS
    deploy previously installed (tracked in ~/.claude/.noe-manifest-*), then
    redeploys. Never touches projects/ (Claude Code memory + session
    transcripts), settings.json, commands/, plugins/, or credentials, and never
    removes agents or skills you authored yourself, nor Anthropic's official
    skills. Every destructive step backs up to ~/.claude/backups first.

.EXAMPLE
    .\deploy_agents.ps1
    .\deploy_agents.ps1 -ForceWipe
    .\deploy_agents.ps1 -RepoUrl "https://github.com/myorg/my-fork.git"
#>

param(
    [string]$RepoUrl = "https://github.com/advisely/claude-code-agents-team-nation-of-elites.git",
    [string]$RepoDir = (Join-Path $env:TEMP "nation-of-elites"),
    [string]$ClaudeDirOverride = "",
    [switch]$AllHomes,
    [switch]$ListHomes,
    [switch]$ForceWipe
)

$ErrorActionPreference = "Stop"

# --- Source paths (fixed) ---
$AgentsSrc = Join-Path $RepoDir "agents"
$SkillsSrc = Join-Path $RepoDir "skills"

# ── Which Claude install are we targeting? ───────────────────────────────────
# $env:USERPROFILE alone is wrong on any machine with more than one account, or
# when the script is run elevated as a different user. Resolve deliberately and
# state which install is being written to.

# Every plausible Claude install on this machine, deduplicated.
function Get-ClaudeHomes {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($env:CLAUDE_CONFIG_DIR) { $candidates.Add($env:CLAUDE_CONFIG_DIR) }
    if ($env:USERPROFILE)       { $candidates.Add((Join-Path $env:USERPROFILE ".claude")) }
    $usersRoot = Split-Path $env:USERPROFILE -Parent
    if ($usersRoot -and (Test-Path $usersRoot)) {
        Get-ChildItem -Path $usersRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin @('Public','Default','Default User','All Users') } |
            ForEach-Object { $candidates.Add((Join-Path $_.FullName ".claude")) }
    }
    return @($candidates | ForEach-Object { $_.TrimEnd('\','/') } | Select-Object -Unique)
}

# An install is "real" if Claude Code has actually run there.
function Test-RealInstall($Path) {
    if (-not (Test-Path $Path)) { return $false }
    return (Test-Path (Join-Path $Path "history.jsonl")) -or
           (Test-Path (Join-Path $Path "projects"))      -or
           (Test-Path (Join-Path $Path "settings.json"))
}

# Most recently touched install wins when we have to guess. Probe only artifacts
# a *human using Claude* produces. settings.json is deliberately excluded:
# `plugin install` rewrites it, which would make a dormant install look active
# the moment you deploy to it.
function Get-InstallActivity($Path) {
    $newest = [datetime]::MinValue
    foreach ($p in @("history.jsonl","projects","sessions","shell-snapshots","todos")) {
        $full = Join-Path $Path $p
        if (Test-Path $full) {
            $t = (Get-Item $full -ErrorAction SilentlyContinue).LastWriteTime
            if ($t -and $t -gt $newest) { $newest = $t }
        }
    }
    return $newest
}

function Show-ClaudeHomes {
    Write-Host ""
    Write-Host "  Claude Code installs detected on this machine:" -ForegroundColor White
    $real = @(Get-ClaudeHomes | Where-Object { Test-RealInstall $_ })
    if (-not $real) { Write-Warn "None found."; return }
    $mostRecent = ($real | Sort-Object { Get-InstallActivity $_ } -Descending | Select-Object -First 1)
    foreach ($h in $real) {
        $days = [int]((Get-Date) - (Get-InstallActivity $h)).TotalDays
        $mark = if ($h -eq $mostRecent) { "<- most recently used" } else { "" }
        Write-Host ("    {0,-46} last active {1,-6} {2}" -f $h, "${days}d", $mark)
    }
    Write-Host ""
}

function Resolve-ClaudeDir {
    if ($ClaudeDirOverride)      { return $ClaudeDirOverride.TrimEnd('\','/') }   # explicit wins
    if ($env:CLAUDE_CONFIG_DIR)  { return $env:CLAUDE_CONFIG_DIR.TrimEnd('\','/') } # Claude Code's own var
    return (Join-Path $env:USERPROFILE ".claude")
}

# All destination paths derive from the target install, so they are recomputed
# per target rather than fixed at startup — that is what lets -AllHomes run the
# same deploy against several installs in one invocation.
# Note: <target>/projects (memory + session transcripts) is intentionally NOT
# referenced — the deploy never touches user data.
function Set-TargetPaths($Path) {
    $script:ClaudeDir      = $Path.TrimEnd('\','/')
    $script:AgentsDst      = Join-Path $script:ClaudeDir "agents"
    $script:SkillsDst      = Join-Path $script:ClaudeDir "skills"
    # Manifests record exactly what this deploy installed, so a later run can
    # purge its own stale output without deleting anything the user put there.
    $script:ManifestAgents = Join-Path $script:ClaudeDir ".noe-manifest-agents"
    $script:ManifestSkills = Join-Path $script:ClaudeDir ".noe-manifest-skills"
    $script:BackupRoot     = Join-Path $script:ClaudeDir "backups"
}

# --- Helpers ---
function Write-Banner($Title) {
    $line = [string]::new([char]0x2501, 68)
    Write-Host ""
    Write-Host "  $([char]0x250F)$line$([char]0x2513)" -ForegroundColor Magenta
    Write-Host "  $([char]0x2503) $Title" -ForegroundColor Magenta
    Write-Host "  $([char]0x2517)$line$([char]0x251B)" -ForegroundColor Magenta
}

function Write-Info($Message) {
    Write-Host "  > $Message" -ForegroundColor Cyan
}

function Write-Ok($Message) {
    Write-Host "  [OK] $Message" -ForegroundColor Green
}

function Write-Warn($Message) {
    Write-Host "  [!!] $Message" -ForegroundColor Yellow
}

# --- Native command helper ---
# With $ErrorActionPreference = "Stop", Windows PowerShell 5.1 turns ANY native
# command's stderr output into a terminating NativeCommandError - even when the
# command succeeded (exit code 0). Tools that write progress or notices to
# stderr (git, semgrep, pip shims) would abort the whole deploy.
#
# Route native calls through this helper: stderr is captured instead of thrown,
# and the exit code becomes the authoritative success signal.
function Invoke-Native {
    param(
        [Parameter(Mandatory)][string]$Exe,
        [string[]]$Arguments = @(),
        [switch]$Quiet
    )
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        # Stderr lines arrive as ErrorRecords, which Out-String renders with a
        # PowerShell position block ("At ...ps1:175 char:19"). Keep only their
        # message text, and drop the empty RemoteException placeholder record.
        $output = & $Exe @Arguments 2>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { "$_" }
        } | Where-Object { $_ -and $_ -ne 'System.Management.Automation.RemoteException' }
        $code = $LASTEXITCODE
    } catch {
        $output = $_.Exception.Message
        $code = 1
    } finally {
        $ErrorActionPreference = $previous
    }
    if (-not $Quiet -and $output) {
        $output | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray }
    }
    [pscustomobject]@{
        ExitCode = if ($null -eq $code) { 0 } else { $code }
        Output   = ($output | Out-String).Trim()
    }
}

# [Environment]::UserInteractive stays true under `powershell -NonInteractive`,
# where Read-Host throws and aborts the run. Treat that flag, and redirected
# stdin, as non-interactive.
function Test-Interactive {
    if (-not [Environment]::UserInteractive) { return $false }
    if ([Console]::IsInputRedirected) { return $false }
    $nonInteractiveFlag = [Environment]::GetCommandLineArgs() | Where-Object { $_ -match '^-noni' }
    return -not $nonInteractiveFlag
}

# --- Model alias helpers (v4.2.0) ---
# `haiku` -> claude-haiku-5-5 needs Claude Code >= 2.1.293 (`sonnet` >= 2.1.284, `opus` >= 2.1.280).
$MinClaudeVersion = [version]"2.1.293"

# Returns $true/$false, or $null when the text holds no dotted-numeric version.
# [version] compares numerically per component, so 2.1.1000 > 2.1.284.
function Test-ClaudeVersionOk([string]$Text, [version]$Minimum) {
    if ($Text -notmatch '\b(\d+)\.(\d+)\.(\d+)\b') { return $null }
    try { $v = [version]"$($Matches[1]).$($Matches[2]).$($Matches[3])" } catch { return $null }
    return ($v -ge $Minimum)
}

# A .git directory can exist yet be unusable - an interrupted clone, a corrupted
# index, or a tree copied across filesystems. Test-Path alone is not enough;
# ask git whether it can actually resolve the repository.
function Test-GitRepo($Path) {
    if (-not (Test-Path (Join-Path $Path ".git"))) { return $false }
    return (Invoke-Native git @("-C", $Path, "rev-parse", "--git-dir") -Quiet).ExitCode -eq 0
}

# Three states, because they demand opposite responses:
#   valid    git resolved the repository
#   refused  git FOUND a repository and declined to use it - safe.directory /
#            "dubious ownership", which is routine on UNC paths such as
#            \\wsl.localhost\Ubuntu\... and on drives shared between accounts
#   invalid  there is no usable repository here
# Collapsing "refused" into "invalid" is how a permission complaint becomes a
# directory deletion: git says "I will not look at this", the caller hears
# "there is nothing here", and replaces a healthy working tree.
function Get-GitRepoState($Path) {
    if (-not (Test-Path (Join-Path $Path ".git"))) { return "invalid" }
    $probe = Invoke-Native git @("-C", $Path, "rev-parse", "--git-dir")
    if ($probe.ExitCode -eq 0) { return "valid" }
    if ($probe.Output -match "dubious ownership|safe\.directory|detected dubious") { return "refused" }
    return "invalid"
}

# Guard against a mis-set -RepoDir wiping something important.
function Assert-SafeCachePath($Path) {
    $resolved = [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    $forbidden = @(
        $env:USERPROFILE, $env:SystemDrive, $env:SystemRoot, $env:TEMP
    ) | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\', '/') }
    if ([string]::IsNullOrWhiteSpace($resolved) -or $forbidden -contains $resolved) {
        Write-Error "Refusing to use '$resolved' as the repo cache directory."
        exit 1
    }
    # Anywhere inside ANY Claude install is off-limits, not just the one being
    # targeted: the cache gets force-removed when it is corrupt, and a stray
    # -RepoDir pointing at e.g. another user's .claude\projects would take that
    # user's memory with it — even though this run never meant to write there.
    # NB: not $home — that is a read-only automatic variable in PowerShell.
    $sep = [System.IO.Path]::DirectorySeparatorChar
    foreach ($claudeHome in (Get-ClaudeHomes)) {
        $h = $claudeHome.TrimEnd('\', '/')
        if ($resolved -eq $h -or $resolved.StartsWith($h + $sep, [StringComparison]::OrdinalIgnoreCase)) {
            Write-Error "Refusing to use '$resolved' as the repo cache directory (inside Claude install $h)."
            exit 1
        }
    }
    return $resolved
}

# Timestamped copy of anything we are about to delete from. Deletion in this
# script is manifest-scoped and should never surprise anyone - but "should
# never" is not a recovery plan, so keep one.
function Backup-Path($Source, $Label) {
    if (-not (Test-Path $Source)) { return }
    if (-not (Test-Path $BackupRoot)) {
        New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null
    }
    $dest = Join-Path $BackupRoot ("{0}-{1}" -f $Label, (Get-Date -Format "yyyyMMdd-HHmmss"))
    try {
        Copy-Item -Path $Source -Destination $dest -Recurse -Force -ErrorAction Stop
        Write-Info "Backup written: $dest"
    } catch {
        Write-Error "Could not back up $Source - aborting rather than deleting unbacked data."
        exit 1
    }
}

# Relative paths of every file under a directory, sorted.
function Get-RelativeFiles($Root) {
    if (-not (Test-Path $Root)) { return @() }
    $full = (Resolve-Path $Root).Path.TrimEnd('\', '/')
    return @(Get-ChildItem -Path $full -Recurse -File -Force -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName.Substring($full.Length + 1) } | Sort-Object)
}

# Top-level entry names under a directory, sorted.
function Get-TopLevelNames($Root) {
    if (-not (Test-Path $Root)) { return @() }
    return @(Get-ChildItem -Path $Root -Force -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Name } | Sort-Object)
}

# Windows PowerShell 5.1's `-Encoding UTF8` always emits a BOM, which would ride
# along on the first manifest entry and stop it from ever matching a real path.
# Write BOM-less, and strip one on read for manifests older than this fix.
function Write-Manifest($Path, $Lines) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($Path, [string[]]@($Lines), $utf8NoBom)
}

function Read-Manifest($Path) {
    if (-not (Test-Path $Path)) { return $null }
    return @(Get-Content -Path $Path -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Trim([char]0xFEFF).Trim() } |
        Where-Object { $_ })
}

# --- Pre-flight ---
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Error "Git is required. Install from https://git-scm.com/downloads/win"
    exit 1
}

if ($ListHomes) {
    Show-ClaudeHomes
    Write-Info "Deploy to one:  .\deploy_agents.ps1 -ClaudeDirOverride <path>"
    Write-Info "Deploy to all:  .\deploy_agents.ps1 -AllHomes"
    exit 0
}

# --- 1. Clone or Update ---
Write-Banner "Syncing Repository"

$RepoDir = Assert-SafeCachePath $RepoDir
$needClone = $true

# The discard-and-reclone recovery below is only ever safe against the managed
# cache this script owns. A directory the caller named is theirs, may be a live
# working tree, and is never ours to delete.
$RepoDirIsOurs = -not $PSBoundParameters.ContainsKey('RepoDir')

$repoState = Get-GitRepoState $RepoDir

if ($repoState -eq "valid") {
    Write-Info "Updating existing clone at $RepoDir"
    $fetch = Invoke-Native git @("-C", $RepoDir, "fetch", "--all", "--prune") -Quiet
    $pull  = Invoke-Native git @("-C", $RepoDir, "pull", "--ff-only") -Quiet
    if ($fetch.ExitCode -eq 0 -and $pull.ExitCode -eq 0) {
        $needClone = $false
    } elseif ($RepoDirIsOurs) {
        # Diverged branch, shallow clone, detached HEAD, or offline. The managed
        # cache is disposable, so discard it rather than failing the deploy.
        Write-Warn "Update failed (diverged, shallow, or offline) - re-cloning"
    } else {
        # Same symptom, different directory: this one is the caller's. A diverged
        # or offline working tree is a normal state, not damage.
        Write-Warn "Could not fast-forward $RepoDir (diverged, offline, or local commits)"
        Write-Info "Deploying from the tree as it stands - it is yours, so it is not being replaced"
        $needClone = $false
    }
} elseif ($repoState -eq "refused") {
    Write-Error @"
git found a repository at $RepoDir but refused to use it:
    fatal: detected dubious ownership in repository

This is a PERMISSION refusal, not a corrupt clone, and the directory must not
be replaced. It is the usual result of reaching a WSL or network path from
Windows. Either trust it:

    git config --global --add safe.directory '$RepoDir'

or omit -RepoDir and let this script use its own cache at
$(Join-Path $env:TEMP "nation-of-elites").
"@
    exit 1
} elseif (Test-Path $RepoDir) {
    if (-not $RepoDirIsOurs) {
        Write-Error @"
-RepoDir points at $RepoDir, which exists but is not a git clone.

Refusing to delete a directory you named explicitly. Remove it yourself if that
is what you intend, or omit -RepoDir to use the managed cache at
$(Join-Path $env:TEMP "nation-of-elites").
"@
        exit 1
    }
    Write-Warn "Cache at $RepoDir is not a valid git clone - replacing it"
}

if ($needClone) {
    if (Test-Path $RepoDir) {
        if (-not $RepoDirIsOurs) {
            Write-Error "Refusing to delete caller-supplied -RepoDir $RepoDir"
            exit 1
        }
        Remove-Item $RepoDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    $parent = Split-Path $RepoDir -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    Write-Info "Cloning into $RepoDir"
    $clone = Invoke-Native git @("clone", $RepoUrl, $RepoDir)
    if ($clone.ExitCode -ne 0 -or -not (Test-GitRepo $RepoDir)) {
        Write-Error "git clone failed. Check network access and that $RepoUrl is reachable."
        exit 1
    }
}
Write-Ok "Repository synced"

function Invoke-DeployToTarget($TargetDir) {
Set-TargetPaths $TargetDir
Write-Banner "Target: $script:ClaudeDir"

# --- 2. Sanitize (data-safe) ---
Write-Banner "Sanitizing Workspace (data-safe)"

if (-not (Test-Path $ClaudeDir)) {
    New-Item -ItemType Directory -Force -Path $ClaudeDir | Out-Null
}

if ($ForceWipe) {
    Write-Warn "Force refresh: clearing only content this deploy previously installed"
    Write-Info "Preserving projects/ (memory + session history), settings.json, credentials,"
    Write-Info "your own agents/skills, and Anthropic's official skills"

    # Agents: drop the managed files, keep everything else. Falling back to the
    # whole tree when no manifest exists would delete user-authored agents, so we
    # deliberately do not.
    $managedAgents = Read-Manifest $ManifestAgents
    if ($managedAgents -and (Test-Path $AgentsDst)) {
        Backup-Path $AgentsDst "agents"
        foreach ($rel in $managedAgents) {
            $target = Join-Path $AgentsDst $rel
            if (Test-Path $target) { Remove-Item $target -Force -ErrorAction SilentlyContinue }
        }
        Get-ChildItem -Path $AgentsDst -Recurse -Directory -ErrorAction SilentlyContinue |
            Sort-Object { $_.FullName.Length } -Descending |
            Where-Object { -not (Get-ChildItem $_.FullName -Force -ErrorAction SilentlyContinue) } |
            Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
    }

    # Skills: remove only the skill directories this deploy owns.
    $managedSkills = Read-Manifest $ManifestSkills
    if ($managedSkills -and (Test-Path $SkillsDst)) {
        Backup-Path $SkillsDst "skills"
        foreach ($name in $managedSkills) {
            if ($name -match '[\\/]') { continue }
            $target = Join-Path $SkillsDst $name
            if (Test-Path $target) { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    Write-Ok "Managed content cleared - user data untouched"
} else {
    Write-Info "Non-destructive deploy: only Nation of Elites content is replaced"
    Write-Info "Preserving projects/, settings.json, commands/, plugins/, credentials, and anything you authored"
    Write-Ok "No destructive cleanup needed"
}

# --- 3. Deploy Agents ---
Write-Banner "Deploying Agents"

if (-not (Test-Path $AgentsSrc)) {
    Write-Error "Agents source not found at $AgentsSrc"
    exit 1
}

$newAgentList = Get-RelativeFiles $AgentsSrc

# First run under manifest-scoped deploys. We adopt ONLY the files this repo
# currently ships - never the whole existing tree. An unrecognised agent is
# assumed to be yours, so it is left in place rather than purged.
if (-not (Test-Path $ManifestAgents)) {
    Write-Info "No deploy manifest yet - adopting only Nation of Elites files; anything else is left untouched"
    Write-Manifest $ManifestAgents $newAgentList
}

# Agents retired before manifest tracking existed. Removed unconditionally
# (with a backup) because leaving them shadows the canonical replacement.
$legacyRetired = @("07_Orchestrators\Tech_Lead_Orchestrator.md")
foreach ($legacy in $legacyRetired) {
    $legacyPath = Join-Path $AgentsDst $legacy
    if (Test-Path $legacyPath) {
        Backup-Path $legacyPath ("agent-retired-" + (Split-Path $legacy -Leaf))
        Remove-Item $legacyPath -Force -ErrorAction SilentlyContinue
        Write-Info "Removed retired agent: $legacy"
    }
}

# Purge only files we installed before and the repo no longer ships. Anything
# you added yourself is not in the manifest, so it is never a deletion target.
# This replaces robocopy /MIR, which deleted every extra file in the destination.
if (Test-Path $AgentsDst) {
    $previous = Read-Manifest $ManifestAgents
    if ($previous) {
        $stale = @(Compare-Object -ReferenceObject $previous -DifferenceObject $newAgentList |
            Where-Object { $_.SideIndicator -eq '<=' } | ForEach-Object { $_.InputObject })
        if ($stale.Count -gt 0) {
            Backup-Path $AgentsDst "agents"
            foreach ($rel in $stale) {
                $target = Join-Path $AgentsDst $rel
                if (Test-Path $target) {
                    Remove-Item $target -Force -ErrorAction SilentlyContinue
                    Write-Info "Removed stale managed agent: $rel"
                }
            }
            Get-ChildItem -Path $AgentsDst -Recurse -Directory -ErrorAction SilentlyContinue |
                Sort-Object { $_.FullName.Length } -Descending |
                Where-Object { -not (Get-ChildItem $_.FullName -Force -ErrorAction SilentlyContinue) } |
                Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
        }
    }
}

Write-Info "Copying agents to $AgentsDst"
# /E copies subdirectories including empty ones but, unlike /MIR, never deletes
# anything already in the destination. Removal is the manifest's job above.
robocopy $AgentsSrc $AgentsDst /E /NJH /NJS /NDL /NP /NFL | Out-Null
# robocopy exit codes 0-7 are success (8+ = failure); reset so later logic isn't confused.
if ($LASTEXITCODE -ge 8) { Write-Error "robocopy failed copying agents (code $LASTEXITCODE)"; exit 1 }
$global:LASTEXITCODE = 0
Write-Manifest $ManifestAgents $newAgentList
Write-Ok "Agents deployed"

# --- 4. Deploy Skills ---
Write-Banner "Deploying Skills"

if (Test-Path $SkillsSrc) {
    $newSkillList = Get-TopLevelNames $SkillsSrc

    # Retire skills we shipped previously and no longer do. Scoped to the
    # manifest, so Anthropic's official skills and your own never qualify.
    $previousSkills = Read-Manifest $ManifestSkills
    if ($previousSkills -and (Test-Path $SkillsDst)) {
        $staleSkills = @(Compare-Object -ReferenceObject $previousSkills -DifferenceObject $newSkillList |
            Where-Object { $_.SideIndicator -eq '<=' } | ForEach-Object { $_.InputObject })
        if ($staleSkills.Count -gt 0) {
            Backup-Path $SkillsDst "skills"
            foreach ($name in $staleSkills) {
                if ($name -match '[\\/]') { continue }
                $target = Join-Path $SkillsDst $name
                if (Test-Path $target) {
                    Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
                    Write-Info "Removed retired Nation of Elites skill: $name"
                }
            }
        }
    }

    Write-Info "Installing custom Nation of Elites skills"
    if (-not (Test-Path $SkillsDst)) {
        New-Item -ItemType Directory -Force -Path $SkillsDst | Out-Null
    }
    Copy-Item -Path (Join-Path $SkillsSrc "*") -Destination $SkillsDst -Recurse -Force
    Write-Manifest $ManifestSkills $newSkillList
    Write-Ok "Custom skills installed"
} else {
    Write-Info "No custom skills found (optional)"
}

# Install Anthropic official skills if not already present
$pdfSkill = Join-Path $SkillsDst "pdf"
$docxSkill = Join-Path $SkillsDst "docx"
if (-not (Test-Path $pdfSkill) -and -not (Test-Path $docxSkill)) {
    Write-Info "Installing Anthropic official skills..."
    $tempSkills = Join-Path $env:TEMP "anthropic-skills-$PID"
    try {
        git clone --depth 1 https://github.com/anthropics/skills.git $tempSkills 2>$null
        if (-not (Test-Path $SkillsDst)) {
            New-Item -ItemType Directory -Force -Path $SkillsDst | Out-Null
        }

        # Document skills
        $docSkills = Join-Path $tempSkills "document-skills"
        if (Test-Path $docSkills) {
            Copy-Item -Path (Join-Path $docSkills "*") -Destination $SkillsDst -Recurse -Force -ErrorAction SilentlyContinue
        }

        # Other useful skills
        foreach ($skill in @("mcp-builder", "webapp-testing", "skill-creator", "artifacts-builder", "canvas-design")) {
            $skillPath = Join-Path $tempSkills $skill
            if (Test-Path $skillPath) {
                Copy-Item -Path $skillPath -Destination (Join-Path $SkillsDst $skill) -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        Write-Ok "Anthropic skills installed"
    } catch {
        Write-Warn "Failed to clone Anthropic skills (network issue?). Skipping."
        Write-Info "Install manually later: git clone https://github.com/anthropics/skills.git $SkillsDst"
    } finally {
        if (Test-Path $tempSkills) { Remove-Item $tempSkills -Recurse -Force -ErrorAction SilentlyContinue }
    }
} else {
    Write-Ok "Anthropic skills already installed (skipping)"
}

# --- Validate this target ---
    Invoke-ValidateTarget
}

function Invoke-ValidateTarget {
# --- 7. Validate ---
Write-Banner "Validating Installation"

$failed = $false

# Both gate agents present. v5.0.0 retired the role roster; these two are the
# only agents the repo ships, flat under agents\.
foreach ($gate in @("code-reviewer", "cyber-sentinel")) {
    $gatePath = Join-Path $AgentsDst "$gate.md"
    if (Test-Path $gatePath) {
        Write-Ok "Gate agent present: $gate"
    } else {
        Write-Warn "Missing gate agent at $gatePath"
        $failed = $true
    }
}

# Retired roster left behind. The purge is manifest-scoped, so role files from
# an install that predates manifests, or copied in by hand, are not ours to
# delete. Warn only: someone may have kept a role on purpose. Every v4 division
# directory was named NN_Something.
$staleRoster = @(Get-ChildItem -Path $AgentsDst -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^\d\d_' } | ForEach-Object { $_.Name })
if ($staleRoster.Count -gt 0) {
    Write-Warn "Found pre-v5 role directories under ${AgentsDst}: $($staleRoster -join ', ')"
    Write-Warn "This deploy did not install them, so it left them alone. Remove them by hand unless you kept them on purpose (see MIGRATION_GUIDE.md)."
} else {
    Write-Ok "No stale leftovers: retired role roster not found"
}

# One definition per gate. A leftover v4 Code_Reviewer.md or Cyber_Sentinel.md
# declares the same name: as the new file, and Claude Code may load the old one.
# That is a broken install, so it fails.
foreach ($gate in @("code-reviewer", "cyber-sentinel")) {
    $defs = @(Get-ChildItem -Path $AgentsDst -Recurse -Filter "*.md" -ErrorAction SilentlyContinue |
        Select-String -Pattern "^name:\s*$gate\s*$" -List -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Path })
    if ($defs.Count -gt 1) {
        Write-Warn "More than one file defines '$gate'; Claude Code may load the old one. Keep $(Join-Path $AgentsDst "$gate.md") and remove the rest:"
        $defs | ForEach-Object { Write-Warn "    $_" }
        $failed = $true
    }
}

# Agent count. The repo ships 2; anything above that is yours.
$agentFiles = Get-ChildItem -Path $AgentsDst -Recurse -Filter "*.md" | Measure-Object
$count = $agentFiles.Count
if ($count -ge 2) {
    Write-Ok "Agent definitions installed: $count (2 shipped by Nation of Elites)"
} else {
    Write-Warn "Fewer than 2 agent definitions found: $count (verify deployment)"
}

# Skills count
if (Test-Path $SkillsDst) {
    $skillFiles = Get-ChildItem -Path $SkillsDst -Recurse -Filter "SKILL.md" -ErrorAction SilentlyContinue | Measure-Object
    $skillCount = $skillFiles.Count
    if ($skillCount -ge 3) {
        Write-Ok "Skills count: $skillCount skills available"
    } else {
        Write-Warn "Low skills count: $skillCount (installation may be incomplete)"
    }
}

# Semgrep SAST skill
$semgrepSkill = Join-Path (Join-Path $SkillsDst "semgrep-sast") "SKILL.md"
if (Test-Path $semgrepSkill) {
    Write-Ok "Semgrep SAST skill deployed"
} else {
    Write-Warn "Semgrep SAST skill not found at $semgrepSkill"
}

# Pipeline skills. v4.0.0 consolidated five pipeline skills into the three
# listed below; probing for any other name warns on a correct deployment.
$pipelineSkills = @("pipeline-quality", "pipeline-full-build-cloud", "pipeline-full-build-desktop")
$missingPipeline = @()
foreach ($s in $pipelineSkills) {
    $skillPath = Join-Path (Join-Path $SkillsDst $s) "SKILL.md"
    if (-not (Test-Path $skillPath)) { $missingPipeline += $s }
}
if ($missingPipeline.Count -eq 0) {
    Write-Ok "Pipeline skills deployed (quality + cloud + desktop)"
} else {
    Write-Warn "Pipeline skills not fully deployed - missing: $($missingPipeline -join ', ')"
}

if ($failed) {
    Write-Error "Validation failed - check warnings above"
    exit 2
}

}

# --- Target selection & deploy loop ---
$targets = @()
if ($AllHomes) {
    $targets = @(Get-ClaudeHomes | Where-Object { Test-RealInstall $_ })
    if (-not $targets) {
        Write-Warn "-AllHomes found no existing Claude installs; falling back to $(Resolve-ClaudeDir)"
        $targets = @(Resolve-ClaudeDir)
    }
} else {
    $targets = @(Resolve-ClaudeDir)
}

# Say plainly where this is going. The failure mode this guards against is a
# deploy that "succeeded" against an install nobody actually runs.
Write-Info "Deploying to $($targets.Count) install(s):"
foreach ($t in $targets) {
    $note = if (Test-RealInstall $t) { "" } else { "   (new - no Claude history here)" }
    Write-Host ("    {0}{1}" -f $t, $note)
}

foreach ($t in $targets) { Invoke-DeployToTarget $t }

# --- 5. Official Plugins ---
Write-Banner "Official Plugins - Autoconfiguration"

$claudeCmd = Get-Command claude -ErrorAction SilentlyContinue
if ($claudeCmd) {
    Write-Info "Detecting available official Anthropic plugins..."
    Write-Info "These plugins connect your agents to external services via MCP."
    Write-Host ""

    # Names below are the actual official plugin ids in claude-plugins-official.
    # Note: Jira AND Confluence ship together in the single "atlassian" plugin.
    $plugins = @(
        @{ Name = "github";    Desc = "GitHub (issues, PRs, code search, actions)" },
        @{ Name = "gitlab";    Desc = "GitLab (issues, MRs, pipelines)" },
        @{ Name = "slack";     Desc = "Slack (messaging, channels, notifications)" },
        @{ Name = "atlassian"; Desc = "Atlassian - Jira & Confluence (tickets, sprints, wiki)" },
        @{ Name = "linear";    Desc = "Linear (issues, projects, cycles)" },
        @{ Name = "figma";     Desc = "Figma (design files, components)" },
        @{ Name = "sentry";    Desc = "Sentry (error tracking, performance)" },
        @{ Name = "vercel";    Desc = "Vercel (deployments, preview URLs)" },
        @{ Name = "firebase";  Desc = "Firebase (auth, Firestore, hosting)" },
        @{ Name = "supabase";  Desc = "Supabase (Postgres, auth, storage)" },
        @{ Name = "notion";    Desc = "Notion (docs, databases, wikis)" },
        @{ Name = "asana";     Desc = "Asana (tasks, timelines, portfolios)" }
    )

    Write-Host "  Available plugins:" -ForegroundColor White
    foreach ($p in $plugins) {
        Write-Host ("    {0,-14} {1}" -f $p.Name, $p.Desc) -ForegroundColor Cyan
    }
    Write-Host ""

    if (Test-Interactive) {
        $answer = Read-Host "  Install official plugins interactively? [y/N]"
        if ($answer -match '^[yY]') {
            $installed = 0
            foreach ($p in $plugins) {
                $ans = Read-Host "    Install $($p.Name) ($($p.Desc))? [y/N]"
                if ($ans -match '^[yY]') {
                    Write-Info "Run in Claude Code: /plugin install $($p.Name)@claude-plugins-official"
                    $installed++
                }
            }
            if ($installed -gt 0) {
                Write-Ok "$installed plugin(s) selected. Run the /plugin install commands in Claude Code."
            } else {
                Write-Info "No plugins selected."
            }
        } else {
            Write-Info "Skipping. Install later: /plugin install <name>@claude-plugins-official"
        }
    } else {
        Write-Info "Non-interactive mode. Install plugins in Claude Code: /plugin install <name>@claude-plugins-official"
    }
} else {
    Write-Warn "Claude Code CLI not found. Skipping plugin autoconfiguration."
    Write-Info "Install Claude Code first, then re-run to configure plugins."
}

# --- 6. Semgrep Check ---
Write-Banner "Semgrep SAST Check"

# Semgrep is optional. A missing or broken binary must never fail the deploy -
# the SAST *skill* ships regardless, and the MCP plugin works independently.
$semgrepCmd = Get-Command semgrep -ErrorAction SilentlyContinue
if ($semgrepCmd) {
    $sg = Invoke-Native semgrep @("--version") -Quiet
    $sgVersion = if ($sg.Output -match '\b\d+\.\d+\.\d+\b') { $Matches[0] } else { $null }
    if ($sg.ExitCode -eq 0 -and $sgVersion) {
        Write-Ok "Semgrep installed: v$($sgVersion.Trim())"

        # Check for Semgrep token
        $semgrepSettings = Join-Path (Join-Path $env:USERPROFILE ".semgrep") "settings.yml"
        if (Test-Path $semgrepSettings) {
            Write-Ok "Semgrep token configured ($semgrepSettings)"
        } else {
            Write-Warn "Semgrep token not found. Run 'semgrep login' to authenticate for full rule access."
        }
    } else {
        # Common on Windows: a pip shim resolves on PATH but the interpreter or
        # package behind it is broken or half-installed.
        Write-Warn "Semgrep found on PATH but not runnable (exit $($sg.ExitCode)). Reinstall with: pip install --force-reinstall semgrep"
        Write-Info "Skipping - the Semgrep SAST skill is deployed and unaffected."
    }
} else {
    Write-Warn "Semgrep not installed. Install with: pip install semgrep"
    Write-Info "Semgrep SAST skill is deployed but CLI scanning requires the semgrep binary."
    Write-Info "The Semgrep MCP plugin (if enabled in Claude Code) works independently."
}


# --- 7. Model Alias Preflight (advisory, never fails the deploy, never prompts) ---
Write-Banner "Model Alias Preflight"

$ClaudeVersionStatus = ""
$ProviderPinStatus = ""

# 7a. Claude Code version. Older builds resolve sonnet/opus to older models.
if (Get-Command claude -ErrorAction SilentlyContinue) {
    $cv = Invoke-Native claude @("--version") -Quiet
    $verMatch = if ($cv.Output -match '\b\d+\.\d+\.\d+\b') { $Matches[0] } else { $null }
    $verOk = if ($cv.ExitCode -eq 0 -and $verMatch) { Test-ClaudeVersionOk $verMatch $MinClaudeVersion } else { $null }
    if ($null -eq $verOk) {
        Write-Info "Could not parse 'claude --version' output; skipping version check."
        $ClaudeVersionStatus = "claude version unparseable (check skipped)"
    } elseif ($verOk) {
        Write-Ok "Claude Code $verMatch supports the sonnet/opus/haiku 5.5 aliases (>= $MinClaudeVersion)"
        $ClaudeVersionStatus = "Claude Code $verMatch OK (>= $MinClaudeVersion)"
    } else {
        Write-Warn "Claude Code $verMatch is older than ${MinClaudeVersion}: 'sonnet'/'opus'/'haiku' aliases (agents and per-call model: haiku) will run on older models until you update (run: claude update)"
        $ClaudeVersionStatus = "WARN: Claude Code $verMatch < ${MinClaudeVersion} (run: claude update)"
    }
} else {
    Write-Info "Claude Code CLI not found on PATH; skipping version check (need >= $MinClaudeVersion for the sonnet/opus/haiku aliases)."
    $ClaudeVersionStatus = "claude CLI not found (version check skipped)"
}

# 7b. Third-party providers do not move the aliases; models must be pinned.
$providers = @()
if ($env:CLAUDE_CODE_USE_BEDROCK) { $providers += "Bedrock" }
if ($env:CLAUDE_CODE_USE_VERTEX)  { $providers += "Vertex" }
if ($env:CLAUDE_CODE_USE_FOUNDRY) { $providers += "Foundry" }
if ($providers.Count -eq 0) {
    $ProviderPinStatus = "no third-party provider env detected (aliases resolve natively)"
} else {
    $pinMissing = $false
    if (-not $env:ANTHROPIC_DEFAULT_SONNET_MODEL) {
        $sonnetId = if ($env:CLAUDE_CODE_USE_BEDROCK) { "anthropic.claude-sonnet-5-5" } else { "claude-sonnet-5-5" }
        Write-Warn "Third-party provider detected ($($providers -join ', ')): 'sonnet' stays on an older Sonnet until pinned."
        Write-Info "Add: `$env:ANTHROPIC_DEFAULT_SONNET_MODEL = '$sonnetId'  (persist with: setx ANTHROPIC_DEFAULT_SONNET_MODEL $sonnetId)"
        $pinMissing = $true
    }
    if (-not $env:ANTHROPIC_DEFAULT_HAIKU_MODEL) {
        $haikuId = if ($env:CLAUDE_CODE_USE_BEDROCK) { "anthropic.claude-haiku-5-5" } else { "claude-haiku-5-5" }
        Write-Warn "Third-party provider detected ($($providers -join ', ')): 'haiku' (council-of-experts, per-call model: haiku) stays on an older Haiku until pinned."
        Write-Info "Add: `$env:ANTHROPIC_DEFAULT_HAIKU_MODEL = '$haikuId'  (persist with: setx ANTHROPIC_DEFAULT_HAIKU_MODEL $haikuId)"
        $pinMissing = $true
    }
    if ($env:CLAUDE_CODE_USE_FOUNDRY -and -not $env:ANTHROPIC_DEFAULT_OPUS_MODEL) {
        Write-Warn "Foundry detected: 'opus' stays on Opus 4.6 until pinned."
        Write-Info "Add: `$env:ANTHROPIC_DEFAULT_OPUS_MODEL = 'claude-opus-5-5'  (persist with: setx ANTHROPIC_DEFAULT_OPUS_MODEL claude-opus-5-5)"
        $pinMissing = $true
    }
    $ProviderPinStatus = if ($pinMissing) { "WARN: provider ($($providers -join ', ')) missing model pin(s); see warnings above" } else { "provider ($($providers -join ', ')) model pins set" }
}

# --- 8. Done ---
Write-Banner "Installation Complete"
Write-Host ""
Write-Info "Agents deployed to: $AgentsDst"
Write-Info "Skills deployed to: $SkillsDst"
Write-Info "Claude Code version: $ClaudeVersionStatus"
Write-Info "Provider model pins: $ProviderPinStatus"
Write-Host ""
Write-Info "Works with both Claude Code CLI and VS Code extension."
Write-Info "Run 'claude doctor' to verify your Claude Code installation."
Write-Host ""
