<#
.SYNOPSIS
    Nation of Elites - Agents Deployment Script for Windows

.DESCRIPTION
    End-to-end: clone/pull > sanitize > deploy > validate
    Windows-native equivalent of deploy_agents.sh

.PARAMETER RepoUrl
    Git repository URL. Default: https://github.com/advisely/claude-code-agents-team-nation-of-elites.git

.PARAMETER RepoDir
    Local cache directory for the cloned repo. Default: $env:TEMP\nation-of-elites.
    The default is used only while this account alone can change it: when TEMP
    is outside your profile (a run as SYSTEM, for one), or another account can
    write to the cache, the run clones into a new private folder and removes it
    at the end.

    An elevated run uses no existing clone, neither the default cache nor a
    -RepoDir: your unelevated programs can write to them, and git obeys the
    config and hooks it finds there. It clones afresh into a private folder under
    ProgramData that only SYSTEM and administrators can write to, and git reads
    no settings of your own (a proxy or URL rewrite in your .gitconfig has no
    effect there; the system configuration still applies).

.PARAMETER ClaudeDirOverride
    Explicit Claude install to deploy to. Always wins. Use this on machines with
    more than one account, or when running elevated as a different user.
    Give several to deploy to each of them in one run. Through -Command:
    -ClaudeDirOverride 'C:\a\.claude','D:\b\.claude'; exit $LASTEXITCODE
    (with -File the list arrives as one string; the exit keeps the exit code).
    Precedence: -ClaudeDirOverride, then $env:CLAUDE_CONFIG_DIR, then
    $env:USERPROFILE\.claude.

.PARAMETER AllHomes
    Deploy to every Claude install on this machine that has real Claude history.
    An elevated run deploys only inside your own profile: install locations
    outside it are not looked at, nothing is deployed to them, and that alone
    does not change the exit code. Run the script as each of those accounts.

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

.PARAMETER WithOfficialSkills
    Also install Anthropic's official skills (pdf, docx, pptx, xlsx, ...) that
    are missing from the target. Off by default: Claude already provides them
    on most setups, and a second copy lists each one twice. They come from
    github.com/anthropics/skills, or $env:NOE_OFFICIAL_SKILLS_URL for a mirror.

.PARAMETER Strict
    Exit with code 3 when the overlap check finds anything. Every deploy runs
    the check: this repo also installed as a plugin, a same-named skill, agent
    or command from another plugin or from you, and any same-named file this
    deploy had to replace (backed up first). Without -Strict these are warnings.
    Another plugin's agent that shares a name is only a note, not an overlap.

.PARAMETER KeepLocalSkills
    Leave locally edited skills as they are and deploy everything else. They are
    also exempt from -ForceWipe. A skill the toolkit no longer ships is still
    removed, after the backup of the skills folder.

.PARAMETER ReplaceLocalSkills
    Back each locally edited skill up, then replace it. Not together with
    -KeepLocalSkills.

.NOTES
    Locally edited skills: a skill folder in an install is locally edited when
    its content is none of: the version being deployed, a version this toolkit
    has published (scripts/published-skills.txt in the source), or the version
    the last deploy installed there (.noe-skill-prints in the install). Line
    endings and .DS_Store, Thumbs.db and desktop.ini do not count. An install
    that holds one is not deployed: nothing in it is changed, the other installs
    still are, and the run ends with exit code 5, unless -KeepLocalSkills or
    -ReplaceLocalSkills is given. -ForceWipe alone does not override this.

    Exit codes: 0 done; 2 an install failed validation; 1 a backup could not be written for an install (the
    others are still deployed) or the run stopped on an error; 3 -Strict found
    overlaps; 4 an elevated run skipped an install it was asked to deploy to.
    An elevated run skips an install outside your own profile, or one reached
    through a junction or link.
    5 an install was not deployed because it holds locally edited skills. When
    installs fail for different reasons, the first failure decides the code.

.EXAMPLE
    .\deploy_agents.ps1
    .\deploy_agents.ps1 -ForceWipe
    .\deploy_agents.ps1 -Strict
    .\deploy_agents.ps1 -RepoUrl "https://github.com/myorg/my-fork.git"
#>

param(
    [string]$RepoUrl = "https://github.com/advisely/claude-code-agents-team-nation-of-elites.git",
    [string]$RepoDir = (Join-Path $env:TEMP "nation-of-elites"),
    [string[]]$ClaudeDirOverride = @(),
    [switch]$AllHomes,
    [switch]$ListHomes,
    [switch]$ForceWipe,
    [switch]$WithOfficialSkills,
    [switch]$Strict,
    [switch]$KeepLocalSkills,
    [switch]$ReplaceLocalSkills
)

$ErrorActionPreference = "Stop"

if ($KeepLocalSkills -and $ReplaceLocalSkills) {
    Write-Host "Use -KeepLocalSkills or -ReplaceLocalSkills, not both."
    exit 1
}

# The project the deploy was started from, whose CLAUDE.md is looked at.
$StartDir = (Get-Location -PSProvider FileSystem).ProviderPath

# The discard-and-reclone recovery is only ever safe against the managed cache
# this script owns. A directory the caller named is theirs, may be a live
# working tree, and is never ours to delete.
$RepoDirIsOurs = -not $PSBoundParameters.ContainsKey('RepoDir')

# Folders on this machine that the caller named as a source to clone from.
$NamedSources = @()
if ($PSBoundParameters.ContainsKey('RepoUrl')) { $NamedSources += $RepoUrl }
if ($env:NOE_OFFICIAL_SKILLS_URL) { $NamedSources += $env:NOE_OFFICIAL_SKILLS_URL }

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
    $found = @(Get-ClaudeHomes)
    if ($script:Elevated) {
        # Not even looked at: a link there could lead anywhere, such as a network share.
        $mine = @($found | Where-Object { (Test-InOwnProfile $_) -and -not (Get-LinkOnTheWay (Get-FullTarget $_)) })
        if ($mine.Count -lt $found.Count) {
            Write-Warn "This run is elevated: $($found.Count - $mine.Count) install location(s) outside your own profile, or behind a link, were not looked at."
        }
        $found = $mine
    }
    $real = @($found | Where-Object { Test-RealInstall $_ })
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
    # An explicit -ClaudeDirOverride is handled where the targets are chosen.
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
    $script:SkillPrints    = Join-Path $script:ClaudeDir ".noe-skill-prints"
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
    $restore = @{}
    if ($Exe -eq 'git' -and $script:Elevated) {
        # Your unelevated programs can write your git settings: an elevated git
        # reads none of them, and runs no hook or file watcher.
        if ($Arguments.Count -gt 1 -and $Arguments[0] -eq 'clone') {
            $Arguments = @('clone', '--template=') + @($Arguments[1..($Arguments.Count - 1)])
        }
        $Arguments = @('-c', 'core.hooksPath=NUL', '-c', 'core.fsmonitor=false') + @(Get-SafeDirectoryArgs) + $Arguments
        $restore = Set-EmptyGitHome
    }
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
        foreach ($name in @($restore.Keys)) { [Environment]::SetEnvironmentVariable($name, $restore[$name]) }
    }
    if (-not $Quiet -and $output) {
        $output | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray }
    }
    [pscustomobject]@{
        ExitCode = if ($null -eq $code) { 0 } else { $code }
        Output   = ($output | Out-String).Trim()
    }
}

# git refuses a repository that another account owns, and without your settings
# it knows no exception. These are for this one call and name exact folders:
# the private clone, and the source folders the caller named.
function Get-SafeDirectoryArgs {
    $folders = @()
    if ($script:PrivateCache) { $folders += (Join-Path $script:PrivateCache "repo") }
    foreach ($source in $NamedSources) {
        if (Test-Path -LiteralPath $source -PathType Container) { $folders += (Resolve-Path -LiteralPath $source).ProviderPath }
    }
    $all = @()
    foreach ($folder in $folders) {
        foreach ($form in @($folder, (Get-LongPath $folder))) {
            $path = ($form -replace '\\', '/').TrimEnd('/')
            $all += $path
            $all += "$path/.git"
        }
    }
    return @($all | Select-Object -Unique | ForEach-Object { '-c'; "safe.directory=$_" })
}

# For one git call of an elevated run: HOME and its like become an empty folder
# in the private one, which only an elevated process can write. Returns what the
# variables were. The profile the script itself goes by is not affected.
function Set-EmptyGitHome {
    if (-not $script:PrivateCache) { $script:PrivateCache = New-PrivateCache }
    $folder = Join-Path $script:PrivateCache "git-home"
    $config = Join-Path $script:PrivateCache "gitconfig"
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    if (-not (Test-Path -LiteralPath $config)) { New-Item -ItemType File -Path $config | Out-Null }
    $drive = [System.IO.Path]::GetPathRoot($folder).TrimEnd('\')
    $values = @{ HOME = $folder; USERPROFILE = $folder; HOMEDRIVE = $drive
        HOMEPATH = $folder.Substring($drive.Length); GIT_CONFIG_GLOBAL = $config }
    $was = @{}
    foreach ($name in $values.Keys) {
        $was[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, $values[$name])
    }
    return $was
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

# --- Model alias helpers ---
# The first Claude Code whose opus and sonnet aliases resolve to Opus 5.6 and
# Sonnet 5.6. Newer releases move the aliases to newer models by themselves.
$MinClaudeVersion = [version]"2.1.354"
# The release-cycle skill's scope lock runs on node.
$MinNodeVersion = [version]"18.0.0"

# Returns $true/$false, or $null when the text holds no dotted-numeric version.
# [version] compares numerically per component, so 2.1.1000 > 2.1.284.
function Test-VersionOk([string]$Text, [version]$Minimum) {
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

# The repository address as it may be printed: without a user or password, a
# query or a fragment. A folder on this machine is printed as it is.
function Get-PublicUrl($Url) {
    if ($Url -match '^([A-Za-z]:[\\/]|\\\\|\.)') { return $Url }
    $scheme = ""
    $rest = $Url
    $at = $Url.IndexOf("://")
    if ($at -ge 0) { $scheme = $Url.Substring(0, $at + 3); $rest = $Url.Substring($at + 3) }
    $cut = $rest.IndexOfAny([char[]]'/?#')
    if ($cut -lt 0) { $cut = $rest.Length }
    $server = $rest.Substring(0, $cut)
    $tail = $rest.Substring($cut)
    if ($tail.Contains('@')) { return "<address hidden>" }
    return $scheme + ($server -replace '^.*@', '') + ($tail -replace '[?#].*$', '')
}

# Guard against a mis-set -RepoDir wiping something important.
function Assert-SafeCachePath($Path) {
    # Both sides of each comparison in the long form.
    $resolved = (Get-LongPath ([System.IO.Path]::GetFullPath($Path))).TrimEnd('\', '/')
    $forbidden = @(
        $env:USERPROFILE, $env:SystemDrive, $env:SystemRoot, $env:TEMP
    ) | Where-Object { $_ } | ForEach-Object { (Get-LongPath $_).TrimEnd('\', '/') }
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
        $h = (Get-LongPath $claudeHome).TrimEnd('\', '/')
        if ($resolved -eq $h -or $resolved.StartsWith($h + $sep, [StringComparison]::OrdinalIgnoreCase)) {
            Write-Error "Refusing to use '$resolved' as the repo cache directory (inside Claude install $h)."
            exit 1
        }
    }
    return $resolved
}

# A junction or a directory or file symbolic link.
# A reparse point with no LinkType may be one whose details may not be read:
# then its tag decides. Cloud placeholders have tags of their own.
function Test-LinkItem($Item) {
    if (-not $Item) { return $false }
    if ($Item.LinkType -eq 'Junction' -or $Item.LinkType -eq 'SymbolicLink') { return $true }
    if (-not ($Item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $false }
    $tag = Get-ReparseTag $Item.FullName
    # Mount point (junction), symbolic link, or a tag that could not be read.
    return ($tag -eq 2684354563 -or $tag -eq 2684354572 -or $tag -eq 0)
}

# The reparse tag, read from the parent's listing; 0 when it cannot be.
function Get-ReparseTag($Path) {
    if (-not ('Noe.Reparse' -as [type])) {
        Add-Type -Namespace Noe -Name Reparse -MemberDefinition @'
[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct FindData {
    public uint Attributes; public long Created; public long Accessed; public long Written;
    public uint SizeHigh; public uint SizeLow; public uint Tag; public uint Reserved;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string ShortName;
}
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, EntryPoint = "FindFirstFileW")]
static extern IntPtr FindFirst(string name, out FindData data);
[DllImport("kernel32.dll")]
static extern bool FindClose(IntPtr handle);
public static uint TagOf(string path) {
    FindData data;
    IntPtr handle = FindFirst(path, out data);
    if (handle == new IntPtr(-1)) return 0;
    FindClose(handle);
    return data.Tag;
}
'@
    }
    return [Noe.Reparse]::TagOf($Path)
}

# The item at a path: $null when there is none. Anything else that stops it
# from being read is thrown, so that no caller takes it for "not a link".
function Get-ItemIfAny($Path) {
    try { return (Get-Item -LiteralPath $Path -Force -ErrorAction Stop) }
    catch [System.Management.Automation.ItemNotFoundException] { return $null }
    catch [System.Management.Automation.DriveNotFoundException] { return $null }
}

# Every entry under a directory, parents before what they hold. A junction or
# link met on the way is listed and never entered: Windows PowerShell 5.1's
# -Recurse may follow it out of the install. The root itself is entered.
# Each entry carries RelativePath, built from the names met on the way. Cutting
# the root off FullName is wrong when the root is written with short (8.3)
# names, as TEMP may be: FullName then has the long ones.
function Get-TreeItems($Root) {
    $pending = New-Object System.Collections.Generic.Stack[object]
    $pending.Push(@($Root, ""))
    while ($pending.Count -gt 0) {
        $dir, $prefix = $pending.Pop()
        foreach ($item in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
            $rel = if ($prefix) { Join-Path $prefix $item.Name } else { $item.Name }
            Add-Member -InputObject $item -NotePropertyName RelativePath -NotePropertyValue $rel -Force -PassThru
            if ($item.PSIsContainer -and -not (Test-LinkItem $item)) { $pending.Push(@($item.FullName, $rel)) }
        }
    }
}

# Deletes a file or a tree. A link in it is removed as a link: a recursive
# delete would empty the folder it points to.
function Remove-Tree($Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item) { return }
    if (Test-LinkItem $item) { Remove-Link $Path; return }
    if ($item.PSIsContainer) {
        foreach ($child in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) { Remove-Tree $child.FullName }
        if (@(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue).Count -gt 0) { return }
    }
    Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
}

# Removes the folders under a root that hold nothing, deepest first.
function Remove-EmptyFolders($Root) {
    $folders = @(Get-TreeItems $Root | Where-Object { $_.PSIsContainer -and -not (Test-LinkItem $_) } |
        Sort-Object { $_.FullName.Length } -Descending)
    foreach ($folder in $folders) {
        # Never recursive: a folder that holds anything stays.
        try { [System.IO.Directory]::Delete($folder.FullName) } catch { }
    }
}

# Copies a file or a tree. Links inside it are named and left out: following
# one would copy files from outside the install.
function Copy-Tree($Source, $Destination) {
    if (Test-Path -LiteralPath $Source -PathType Leaf) {
        Copy-Item -LiteralPath $Source -Destination $Destination -Force -ErrorAction Stop
        return
    }
    New-Item -ItemType Directory -Force -Path $Destination -ErrorAction Stop | Out-Null
    foreach ($child in @(Get-ChildItem -LiteralPath $Source -Force -ErrorAction Stop)) {
        if (Test-LinkItem $child) {
            Write-Info "Not copied into the backup (a link; what it points to stays where it is): $($child.FullName)"
            continue
        }
        Copy-Tree $child.FullName (Join-Path $Destination $child.Name)
    }
}

# A copy writes through a link in its way, so a link that sits where the source
# has something is removed first, as a link.
function Remove-LinksInTheWay($Source, $Destination, $What, [switch]$FoldersOnly, [string[]]$Skip = @()) {
    if (-not (Test-Path -LiteralPath $Source)) { return }
    # Parents come first, so nothing is looked at through a link.
    foreach ($item in @(Get-TreeItems $Source)) {
        if ($FoldersOnly -and -not $item.PSIsContainer) { continue }
        $rel = $item.RelativePath
        # A top-level entry that is left as it is, with all it holds.
        if ($Skip -contains ($rel -split '[\\/]')[0]) { continue }
        $there = Join-Path $Destination $rel
        if (Test-IsLink $there) {
            Remove-Link $there
            $script:ForeignReplaced += "$What $rel, which was a link (the link was replaced; what it pointed to was left as it was)"
        }
    }
}

# What Backup-Path throws: the install it was for is given up, not the run.
$BackupFailed = "NOE-BACKUP-FAILED"

# Timestamped copy of anything we are about to delete from. Deletion in this
# script is manifest-scoped and should never surprise anyone - but "should
# never" is not a recovery plan, so keep one.
function Backup-Path($Source, $Label) {
    if (-not (Test-Path $Source)) { return }
    try {
        if (-not (Test-Path $BackupRoot)) {
            New-Item -ItemType Directory -Force -Path $BackupRoot -ErrorAction Stop | Out-Null
        }
        $base = Join-Path $BackupRoot ("{0}-{1}" -f $Label, (Get-Date -Format "yyyyMMdd-HHmmss"))
        $dest = $base
        for ($i = 2; Test-Path -LiteralPath $dest; $i++) { $dest = "$base-$i" }
        # A directory reached through a link is copied by content: a copy of
        # the link alone would leave nothing to restore.
        Copy-Tree $Source $dest
        Write-Info "Backup written: $dest"
    } catch {
        Write-Warn "Could not back up $Source - aborting rather than deleting unbacked data."
        throw $BackupFailed
    }
}

# Relative paths of every file under a directory, sorted.
function Get-RelativeFiles($Root) {
    if (-not (Test-Path $Root)) { return @() }
    return @(Get-TreeItems $Root | Where-Object { -not $_.PSIsContainer } |
        ForEach-Object { $_.RelativePath } | Sort-Object)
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

# A manifest is a file in the home being deployed to, so its lines are not
# trusted as paths: an entry may only name something inside the directory it
# belongs to. Anything else is skipped and reported.
function Test-ManagedPath($Rel, [switch]$NameOnly) {
    $ok = [bool]$Rel
    if ($ok) {
        try { if ([System.IO.Path]::IsPathRooted($Rel)) { $ok = $false } } catch { $ok = $false }
    }
    if ($ok) {
        $parts = @($Rel -split '[\\/]')
        if ($NameOnly -and $parts.Count -ne 1) { $ok = $false }
        foreach ($part in $parts) { if ($part -eq '' -or $part -eq '.' -or $part -eq '..') { $ok = $false } }
    }
    if ($ok -and -not $NameOnly) {
        # A linked folder on the way would lead a delete somewhere else.
        $walk = $AgentsDst
        for ($i = 0; $i -lt $parts.Count - 1; $i++) {
            $walk = Join-Path $walk $parts[$i]
            if (Test-IsLink $walk) { $ok = $false; break }
        }
    }
    if (-not $ok -and $Rel) { Write-Warn "Ignoring manifest entry that does not name something this deploy installed: $Rel" }
    return $ok
}

# --- Locally edited skills ---
# The fingerprint of a skill folder is the SHA-256 of one "<sha256>  <path>"
# line per file, sorted by path in byte order, each file hashed without its CR
# bytes. deploy_agents.sh and gen-published-skills.sh compute the same.
function Get-BytesHash([byte[]]$Bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return [System.BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

# $null when the folder has no fingerprint: it holds a link, or something in it
# cannot be read. Files and folders are the only other things here.
function Get-SkillPrint($Dir) {
    try {
        $root = Get-Item -LiteralPath $Dir -Force -ErrorAction Stop
        if ((Test-LinkItem $root) -or -not $root.PSIsContainer) { return $null }
        $latin1 = [System.Text.Encoding]::GetEncoding(28591)   # one character per byte
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        # Keyed by the bytes of the path, so that the order is byte order.
        $lines = New-Object 'System.Collections.Generic.SortedDictionary[string,string]' ([System.StringComparer]::Ordinal)
        $pending = New-Object System.Collections.Generic.Stack[object]
        $pending.Push(@($root.FullName, ""))
        while ($pending.Count -gt 0) {
            $folder, $prefix = $pending.Pop()
            foreach ($item in @(Get-ChildItem -LiteralPath $folder -Force -ErrorAction Stop)) {
                if (Test-LinkItem $item) { return $null }
                $rel = $prefix + $item.Name
                if ($item.PSIsContainer) { $pending.Push(@($item.FullName, "$rel/")); continue }
                if (@('.DS_Store', 'Thumbs.db', 'desktop.ini') -ccontains $item.Name) { continue }
                $text = $latin1.GetString([System.IO.File]::ReadAllBytes($item.FullName)).Replace("`r", "")
                $lines.Add([System.BitConverter]::ToString($utf8.GetBytes($rel)), "$(Get-BytesHash ($latin1.GetBytes($text)))  $rel`n")
            }
        }
        return (Get-BytesHash ($utf8.GetBytes((-join @($lines.Values)))))
    } catch { return $null }
}

# The well-formed lines of a list of fingerprints. Anything else is ignored.
function Get-PrintLines($Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    return @(Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue |
        Where-Object { $_ -cmatch '\A[0-9a-f]{64} [A-Za-z0-9._-]+\z' })
}

# The names of this install's locally edited skills. Reads only.
function Find-LocalEdits {
    if (-not ((Test-Path -LiteralPath $SkillsSrc) -and (Test-Path -LiteralPath $SkillsDst -PathType Container))) { return @() }
    $known = @(Get-PrintLines (Join-Path (Join-Path $RepoDir "scripts") "published-skills.txt")) +
        @(Get-PrintLines $SkillPrints)
    $edited = @()
    foreach ($name in @(Get-TopLevelNames $SkillsSrc)) {
        $source = Join-Path $SkillsSrc $name
        $existing = Join-Path $SkillsDst $name
        if (-not (Test-Path -LiteralPath $source -PathType Container)) { continue }
        # A link, or a file where the folder goes, is dealt with where skills are copied.
        if ((Test-IsLink $existing) -or -not (Test-Path -LiteralPath $existing -PathType Container)) { continue }
        $print = Get-SkillPrint $existing
        if ($print -and (($print -ceq (Get-SkillPrint $source)) -or ($known -ccontains "$print $name"))) { continue }
        $edited += $name
    }
    return $edited
}

function Show-LocalEdits {
    $from = $SkillsSrc
    # A private clone is removed when the run ends.
    if ($script:PrivateCache -and (Test-UnderFolder $SkillsSrc $script:PrivateCache)) { $from = "<a clone of the source>\skills" }
    Write-Warn "Not deployed: $ClaudeDir holds skills that were edited locally. Nothing in this install was changed."
    foreach ($name in $script:LocalEdited) {
        Write-Warn "Locally edited skill '$name'. To see the difference:"
        Write-Host "      git diff --no-index `"$(Join-Path $from $name)`" `"$(Join-Path $SkillsDst $name)`""
    }
    Write-Info "To keep them as they are and deploy everything else, run again with -KeepLocalSkills"
    Write-Info "To back them up and replace them, run again with -ReplaceLocalSkills"
}

# What this deploy installed, so that the next one knows it is no local edit.
# A kept skill keeps the line it had.
function Write-SkillPrints($Names) {
    $old = @(Get-PrintLines $SkillPrints)
    $lines = @()
    foreach ($name in $Names) {
        $source = Join-Path $SkillsSrc $name
        if (-not (Test-Path -LiteralPath $source -PathType Container)) { continue }
        if ($KeepLocalSkills -and ($script:LocalEdited -contains $name)) {
            $lines += @($old | Where-Object { ($_ -split ' ')[1] -ceq $name } | Select-Object -First 1)
        } else {
            $print = Get-SkillPrint $source
            if ($print) { $lines += "$print $name" }
        }
    }
    # A link is removed as a link, so nothing is written through it.
    if (Test-IsLink $SkillPrints) { Remove-Link $SkillPrints }
    Write-Manifest $SkillPrints $lines
}

# --- Overlap check ---
# A deploy that copies cleanly can still leave a mess: the same skill listed
# twice, or two things answering to one name. This looks for every overlap that
# can be seen on disk and names what to do about it. It warns; it deletes
# nothing, because none of it is this deploy's to delete.
$script:OurSkillNames   = @()   # skills this repo ships
$script:OurAgentNames   = @()   # agent name: values this repo ships
$script:ForeignReplaced = @()   # same-named files this run replaced
$script:OverlapSeen     = @{}   # plugin|kind|name already reported for this target
$script:PluginHits      = @()   # shared names of the plugin being scanned
$CollapseAbove          = 5     # a plugin sharing more names than this gets one line
$script:OverlapCount    = 0     # this target
$script:OverlapTotal    = 0     # every target of this run
$script:SkippedTargets  = @()   # installs this run refused to write to
$script:DeployedTargets = @()   # installs this run deployed to
$script:BackupFailures  = 0     # installs given up because a backup failed
$script:BlockedTargets  = @()   # installs left alone: they hold locally edited skills
$script:KeptSkills      = @()   # skills left as they were, every install of this run
$script:LocalEdited     = @()   # this install's locally edited skills
# Elevated in fact, not only assumed so by the tests.
$script:ReallyElevated = ([System.Security.Principal.WindowsPrincipal][System.Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
# NOE_ASSUME_ELEVATED=1 lets the tests reach the elevated rule; it can only add refusals.
$script:Elevated = ($env:NOE_ASSUME_ELEVATED -eq '1') -or $script:ReallyElevated
$script:RunFailure = 0   # exit code for the end of a run in which an install was not deployed
$script:PrivateCache = ""
$script:AgentNotes = @()  # another plugin's agents with our names, for the plugin being scanned

function Add-RunFailure($Code) { if ($script:RunFailure -eq 0) { $script:RunFailure = $Code } }

# The long form of a path on a local drive, so that C:\Users\RUNNER~1 and
# C:\Users\runneradmin compare as the same folder.
function Get-LongPath($Path) {
    if ($Path -notmatch '^[A-Za-z]:' -or $Path -notmatch '~') { return $Path }
    if (-not ('Noe.Kernel' -as [type])) {
        Add-Type -Namespace Noe -Name Kernel -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetLongPathName(string shortPath, System.Text.StringBuilder longPath, uint size);'
    }
    # Only what exists has a long name; the rest of the path is put back as is.
    $head = $Path
    $tail = @()
    while ($head -and -not (Test-Path -LiteralPath $head)) {
        $tail = @(Split-Path $head -Leaf) + $tail
        $head = Split-Path $head -Parent
    }
    if (-not $head) { return $Path }
    $buffer = New-Object System.Text.StringBuilder 32768
    if ([Noe.Kernel]::GetLongPathName($head, $buffer, 32768) -gt 0) { $head = $buffer.ToString() }
    foreach ($part in $tail) { $head = Join-Path $head $part }
    return $head
}

function Test-UnderFolder($Path, $Folder) {
    if (-not $Path -or -not $Folder) { return $false }
    $p = (Get-FullTarget $Path) + '\'
    $f = (Get-FullTarget $Folder) + '\'
    return $p.StartsWith($f, [System.StringComparison]::OrdinalIgnoreCase)
}

# This account's profile, taken from its token: USERPROFILE is only a variable,
# and 'runas /env' carries another account's over.
$script:OwnProfile = [Environment]::GetFolderPath('UserProfile')
# USERPROFILE as this run was given it, before an elevated run replaces it.
$script:GivenProfile = [string]$env:USERPROFILE
$script:SavedVariables = @{}

function Test-InOwnProfile($Path) { return (Test-UnderFolder $Path $script:OwnProfile) }

# The first junction or link on a path, looking from its end, or "".
function Get-LinkOnTheWay($Path) {
    $walk = $Path
    while ($walk) {
        try { $item = Get-ItemIfAny $walk } catch { return $walk }
        if ($item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $walk }
        $walk = Split-Path $walk -Parent
    }
    return ""
}

function Add-Overlap($Message) {
    Write-Warn $Message
    $script:OverlapCount++
}

# Once per plugin, kind and name, however many versions or scopes are installed.
function Add-PluginOverlap($Key, $Message) {
    if ($script:OverlapSeen.ContainsKey($Key)) { return }
    $script:OverlapSeen[$Key] = $true
    Add-Overlap $Message
}

# One shared name of the plugin being scanned, kept until the plugin is done.
function Add-PluginHit($Kind, $Name, $Message) {
    foreach ($hit in $script:PluginHits) { if ($hit.Kind -eq $Kind -and $hit.Name -eq $Name) { return } }
    $script:PluginHits += @{ Kind = $Kind; Name = $Name; Message = $Message }
}

# The shared names of one kind, shortened: "a, b, c, d and 12 more".
function Get-SharedNames($Hits, $Kind) {
    $names = @($Hits | Where-Object { $_.Kind -eq $Kind } | ForEach-Object { $_.Name })
    if ($names.Count -eq 0) { return "" }
    $text = (@($names | Select-Object -First 4) -join ', ')
    if ($names.Count -gt 4) { $text += " and $($names.Count - 4) more" }
    return $text
}

# A plugin of this toolkit, by the plugin's own name.
function Test-ToolkitPlugin($Plugin, $Own) {
    if ($Own -and $Plugin -ceq $Own) { return $true }
    return ($Plugin -ceq 'noe' -or $Plugin -ceq 'nation-of-elites')
}

# Another plugin's agent is always addressed with the plugin's prefix, so a
# shared agent name is a note and not an overlap.
function Write-AgentNotes($Label, $Key) {
    $notes = @($script:AgentNotes)
    $script:AgentNotes = @()
    if ($notes.Count -eq 0) { return }
    if (($notes.Count + @($script:PluginHits).Count) -gt $CollapseAbove) {
        $names = @($notes | ForEach-Object { $_.Name }) -join ', '
        if (-not $script:OverlapSeen.ContainsKey("$Key|agents-note|$names")) {
            $script:OverlapSeen["$Key|agents-note|$names"] = $true
            Write-Info "Note: plugin $Label also provides agent(s) $names. They are addressed with the plugin prefix, so this is not counted as an overlap."
        }
        return
    }
    foreach ($note in $notes) {
        if ($script:OverlapSeen.ContainsKey("$Key|agent|$($note.Name)")) { continue }
        $script:OverlapSeen["$Key|agent|$($note.Name)"] = $true
        Write-Info $note.Message
    }
}

# Report what was kept for one plugin: name by name when there are few, in one
# line when there are many, which usually means a second copy of this toolkit.
function Write-PluginHits($Label, $Key, $Where) {
    Write-AgentNotes $Label $Key
    $hits = @($script:PluginHits)
    $script:PluginHits = @()
    if ($hits.Count -eq 0) { return }
    if ($hits.Count -gt $CollapseAbove) {
        $parts = @()
        foreach ($pair in @(@("skill", "skills"), @("command", "commands"), @("agent", "agents"))) {
            $names = Get-SharedNames $hits $pair[0]
            if ($names) { $parts += "$($pair[1]): $names" }
        }
        Add-PluginOverlap "$Key|many|" "Plugin $Label shares $($hits.Count) names with this deploy ($($parts -join '; ')).$Where Each of them is offered twice. That many usually means the plugin is another copy of this toolkit: disable or uninstall it, or stop deploying with this script."
        return
    }
    foreach ($hit in $hits) { Add-PluginOverlap "$Key|$($hit.Kind)|$($hit.Name)" $hit.Message }
}

# First name: value in a Markdown frontmatter, without quotes.
function Get-FrontmatterName($File) {
    $hit = Select-String -Path $File -Pattern '^name:\s*(.+?)\s*$' -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($hit) { return $hit.Matches[0].Groups[1].Value.Trim().Trim('"', "'") }
    return ""
}

# $null when the file is absent or cannot be parsed. Claude Code writes UTF-8
# without a BOM, which Windows PowerShell 5.1 reads as ANSI unless told.
function Read-JsonFile($Path) {
    if (-not (Test-Path $Path)) { return $null }
    try { return (Get-Content -Path $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json) } catch { return $null }
}

# "true", "false", or "" when settings.json does not give the plugin a boolean.
function Get-PluginEnabledState($Settings, $Id) {
    if (-not $Settings -or -not $Settings.enabledPlugins) { return "" }
    $prop = $Settings.enabledPlugins.PSObject.Properties |
        Where-Object { $_.Name -eq $Id } | Select-Object -First 1
    if (-not $prop -or $prop.Value -isnot [bool]) { return "" }
    if ($prop.Value) { return "true" }
    return "false"
}

# A junction or symbolic link. Copying onto one writes into whatever it points to.
function Test-IsLink($Path) {
    # What may not be read is treated as a link.
    try { return (Test-LinkItem (Get-ItemIfAny $Path)) } catch { return $true }
}

# Removes the link itself. What it points to is not touched.
function Remove-Link($Path) {
    (Get-Item -LiteralPath $Path -Force).Delete()
}

# A target as one absolute path, for the checks and for every write alike
# (PowerShell and .NET resolve a relative path against different folders).
function Get-FullTarget($Target) {
    return (Get-LongPath ([System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Target)))).TrimEnd('\')
}

# NOE_ASSUME_PROFILE lets the tests stand a folder inside this account's profile
# in for it. A folder anywhere else is ignored, so it can only add refusals.
if ($env:NOE_ASSUME_PROFILE -and (Test-InOwnProfile $env:NOE_ASSUME_PROFILE)) {
    $script:OwnProfile = $env:NOE_ASSUME_PROFILE
}

# An elevated run writes with rights that the owner of another install does
# not have, so something planted there (a link, a crafted manifest) could reach
# files outside it, and no check of the folder closes that for good. So an
# elevated run deploys only inside this account's own profile, and through no
# junction or link. Returns the
# reason to skip a target, or "" to go ahead.
function Get-SkipReason($Target) {
    if (-not $script:Elevated) { return "" }
    $profileVariable = $script:GivenProfile
    if ($profileVariable -and -not ((Test-InOwnProfile $profileVariable) -and (Test-UnderFolder $script:OwnProfile $profileVariable))) {
        return "this run is elevated and USERPROFILE ($profileVariable) is not this account's own profile ($($script:OwnProfile))"
    }
    $full = Get-FullTarget $Target
    if (-not (Test-InOwnProfile $full)) { return "this run is elevated and $full is outside your own profile" }
    # What an unelevated process could have planted: a write or a delete would
    # follow it to files that only an elevated run can change.
    $paths = @($full) + @('agents', 'skills', 'backups', '.noe-manifest-agents', '.noe-manifest-skills', '.noe-skill-prints' |
        ForEach-Object { Join-Path $full $_ })
    foreach ($path in $paths) {
        $link = Get-LinkOnTheWay $path
        if ($link) { return "this run is elevated and $path is, or passes through, a link ($link)" }
    }
    return ""
}

# True when two files, or two directory trees, hold the same content.
function Test-SameTree($A, $B) {
    try { return (Test-SameTreeUnsafe $A $B) } catch { return $false }   # unreadable counts as different
}

function Test-SameTreeUnsafe($A, $B) {
    $aFile = Test-Path $A -PathType Leaf
    $bFile = Test-Path $B -PathType Leaf
    if ($aFile -or $bFile) {
        if (-not ($aFile -and $bFile)) { return $false }
        return (Get-FileHash -Path $A).Hash -eq (Get-FileHash -Path $B).Hash
    }
    # A link inside makes a copy differ, and nothing is read through it.
    if (@(Get-TreeItems $B | Where-Object { Test-LinkItem $_ }).Count -gt 0) { return $false }
    $fa = @(Get-RelativeFiles $A)
    $fb = @(Get-RelativeFiles $B)
    if (($fa -join "`n") -ne ($fb -join "`n")) { return $false }
    foreach ($rel in $fa) {
        if ((Get-FileHash -Path (Join-Path $A $rel)).Hash -ne (Get-FileHash -Path (Join-Path $B $rel)).Hash) { return $false }
    }
    return $true
}

# Keep every skill, command or agent under one plugin directory that shares a
# name with something this repo ships. Write-PluginHits reports them.
function Find-PluginOverlaps($Root, $Label, $Namespace, $Where, $Own) {
    $skillsRoot = Join-Path $Root "skills"
    if (Test-Path $skillsRoot) {
        foreach ($d in @(Get-ChildItem -Path $skillsRoot -Directory -ErrorAction SilentlyContinue)) {
            if (-not (Test-Path (Join-Path $d.FullName "SKILL.md"))) { continue }
            if ($script:OurSkillNames -contains $d.Name) {
                Add-PluginHit "skill" $d.Name "Skill '$($d.Name)' is also provided by plugin $Label (as ${Namespace}:$($d.Name)).$Where Both are listed and either can be picked for the same request: disable the plugin, or remove $(Join-Path $SkillsDst $d.Name)."
            }
        }
    }
    $commandsRoot = Join-Path $Root "commands"
    if (Test-Path $commandsRoot) {
        foreach ($f in @(Get-ChildItem -Path $commandsRoot -Filter "*.md" -File -ErrorAction SilentlyContinue)) {
            if ($script:OurSkillNames -contains $f.BaseName) {
                Add-PluginHit "command" $f.BaseName "Command /$($f.BaseName) from plugin $Label has the same name as the '$($f.BaseName)' skill.$Where"
            }
        }
    }
    $agentsRoot = Join-Path $Root "agents"
    if (Test-Path $agentsRoot) {
        foreach ($f in @(Get-ChildItem -Path $agentsRoot -Filter "*.md" -File -ErrorAction SilentlyContinue)) {
            $n = Get-FrontmatterName $f.FullName
            if (-not $n) { $n = $f.BaseName }
            if ($script:OurAgentNames -contains $n) {
                if (Test-ToolkitPlugin $Namespace $Own) {
                    Add-PluginHit "agent" $n "Agent '$n' is also provided by plugin $Label (as ${Namespace}:$n).$Where Both are offered: name the one you mean, or disable the plugin."
                } elseif (@($script:AgentNotes | ForEach-Object { $_.Name }) -notcontains $n) {
                    $script:AgentNotes += @{ Name = $n; Message = "Agent '$n' is also provided by plugin $Label (as ${Namespace}:$n).$Where Plugin agents are addressed with the plugin prefix, so this is a note, not an overlap." }
                }
            }
        }
    }
}

function Invoke-OverlapCheck {
    Write-Banner "Overlap Check - Plugins, Commands, Other Skills"
    $script:OverlapCount = 0
    $script:OverlapSeen  = @{}
    $pluginsDir    = Join-Path $ClaudeDir "plugins"
    $installedPath = Join-Path $pluginsDir "installed_plugins.json"
    $settings      = Read-JsonFile (Join-Path $ClaudeDir "settings.json")
    $installed     = Read-JsonFile $installedPath

    # 0) Same-named files this run had to replace.
    foreach ($line in $script:ForeignReplaced) { Add-Overlap "Replaced $line." }

    $own = ""
    $manifest = Read-JsonFile (Join-Path (Join-Path $RepoDir ".claude-plugin") "plugin.json")
    if ($manifest -and $manifest.name) { $own = [string]$manifest.name }

    $entries = @()
    if ($installed -and $installed.plugins) {
        $entries = @($installed.plugins.PSObject.Properties)
    } elseif (Test-Path $installedPath) {
        Add-Overlap "Could not read $installedPath, so installed plugins were NOT checked for overlaps."
    }
    foreach ($entry in $entries) {
        $id       = $entry.Name
        $plugin   = ($id -split '@')[0]
        $state    = Get-PluginEnabledState $settings $id
        $installs = @($entry.Value)
        $where    = ""
        if ($state -ne "true") {
            $projects = @($installs | ForEach-Object { [string]$_.projectPath } | Where-Object { $_ } | Sort-Object -Unique)
            if ($projects.Count -gt 0) {
                $where = " settings.json here does not enable it; it is installed for: $($projects -join '; ')."
            } else {
                $where = " settings.json here does not enable it, so this applies only where a project does."
            }
        }

        # 1) This repo installed as a plugin as well. Then every skill and both
        #    agents exist twice: once from the plugin, once from this copy.
        if ($own -and $plugin -eq $own) {
            if ($state -eq "false") {
                Write-Info "Plugin $id is installed but disabled in settings.json: no duplicate listing"
            } elseif ($state -eq "true") {
                Add-Overlap "Plugin $id is enabled AND this script copied the same skills and agents into ${ClaudeDir}: each one is listed twice. Keep one: run '/plugin uninstall $id', or stop deploying with this script."
            } else {
                Add-Overlap "Plugin $id is installed AND this script copied the same skills and agents into ${ClaudeDir}.$where Wherever the plugin is enabled, each one is listed twice. Keep one: run '/plugin uninstall $id' there, or stop deploying with this script."
            }
            continue
        }

        # 2) Another installed plugin that ships one of our names. Plugins
        #    switched off in settings.json are skipped.
        if ($state -eq "false") { continue }
        foreach ($install in $installs) {
            $path = [string]$install.installPath
            if ($path -and (Test-Path $path)) { Find-PluginOverlaps $path $id $plugin $where $own }
        }
        Write-PluginHits $id $id $where
    }

    # Plugins synced from a Claude account live outside installed_plugins.json.
    $synced = Join-Path $pluginsDir "synced"
    if (Test-Path $synced) {
        foreach ($account in @(Get-ChildItem -Path $synced -Directory -ErrorAction SilentlyContinue)) {
            foreach ($p in @(Get-ChildItem -Path $account.FullName -Directory -ErrorAction SilentlyContinue)) {
                $plain = $p.Name -replace '~.*$', ''
                if ($own -and $plain -eq $own) {
                    Add-PluginOverlap "synced:$plain|self|" "Plugin $plain is synced from your Claude account AND this script copied the same skills and agents into ${ClaudeDir}: each one is listed twice. Keep one."
                    continue
                }
                Find-PluginOverlaps $p.FullName "$plain (synced from your Claude account)" $plain "" $own
                Write-PluginHits "$plain (synced from your Claude account)" "synced:$plain" ""
            }
        }
    }

    # 3) Your own slash commands with a skill's name: /name becomes ambiguous.
    $commands = Join-Path $ClaudeDir "commands"
    if (Test-Path $commands) {
        foreach ($f in @(Get-ChildItem -Path $commands -Filter "*.md" -File -ErrorAction SilentlyContinue)) {
            if ($script:OurSkillNames -contains $f.BaseName) {
                Add-Overlap "Command $($f.FullName) has the same name as the '$($f.BaseName)' skill, so /$($f.BaseName) is ambiguous. Rename or remove one."
            }
        }
    }

    # 4) Another skill directory that declares one of our names.
    if (Test-Path $SkillsDst) {
        foreach ($d in @(Get-ChildItem -Path $SkillsDst -Directory -ErrorAction SilentlyContinue)) {
            if ($script:OurSkillNames -contains $d.Name) { continue }
            $skillFile = Join-Path $d.FullName "SKILL.md"
            if (-not (Test-Path $skillFile)) { continue }
            $n = Get-FrontmatterName $skillFile
            if ($n -and ($script:OurSkillNames -contains $n)) {
                Add-Overlap "Skill directory $($d.FullName) declares 'name: $n', the same as this deploy's '$n' skill."
            }
        }
    }

    if ($script:OverlapCount -eq 0) {
        Write-Ok "No overlaps: nothing else on this install shares a name with what was deployed"
    } else {
        Write-Warn "$($script:OverlapCount) overlap(s) to review above. Nothing was deleted on their account."
    }
    $script:OverlapTotal += $script:OverlapCount
}

# --- Retired v4 agents still named in a CLAUDE.md ---
# A warning only: the files are the user's and are never changed.
function Get-PluginJsonName($Dir) {
    $json = Read-JsonFile (Join-Path (Join-Path $Dir ".claude-plugin") "plugin.json")
    if ($json -and $json.name) { return [string]$json.name }
    return ""
}

# True when the directory, or one above it, is this toolkit's repo.
function Test-ToolkitCheckout($Dir) {
    $own = Get-PluginJsonName $RepoDir
    $walk = $Dir
    while ($own -and $walk) {
        $read = $true
        if ($script:Elevated) {
            # Elevated: nothing through a link, and nothing large.
            $file = Join-Path (Join-Path $walk ".claude-plugin") "plugin.json"
            if (Test-Path -LiteralPath $file -PathType Leaf) {
                $read = -not (Get-LinkOnTheWay $file) -and (Get-Item -LiteralPath $file -Force).Length -le 65536
            }
        }
        if ($read -and (Get-PluginJsonName $walk) -ceq $own) { return $true }
        # Elevated: and nothing above the own profile.
        if ($script:Elevated -and (Get-FullTarget $walk) -eq (Get-FullTarget $script:OwnProfile)) { break }
        $walk = Split-Path $walk -Parent
    }
    return $false
}

# The names of the agent files under a folder. Nothing is opened.
function Get-AgentFileNames($Dir) {
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return @() }
    if ($script:Elevated -and (Get-LinkOnTheWay $Dir)) { return @() }
    return @(Get-TreeItems $Dir | Where-Object { -not $_.PSIsContainer -and $_.Name -like '*.md' } | ForEach-Object { $_.BaseName })
}

# -Have names the agents that do exist: a retired name among them is the
# user's own agent, and is left out.
function Test-ClaudeMd($File, [string[]]$Have = @()) {
    $list = Join-Path (Join-Path $RepoDir "scripts") "retired-agents.txt"
    if (-not (Test-Path -LiteralPath $list -PathType Leaf) -or -not (Test-Path -LiteralPath $File -PathType Leaf)) { return }
    # An elevated run reads nothing through a link.
    if ($script:Elevated -and (Get-LinkOnTheWay $File)) { return }
    $text = ""
    try {
        # The length of the open stream is that of the file a link leads to.
        $stream = [System.IO.File]::Open($File, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            if ($stream.Length -gt 1048576) { return }
            $text = (New-Object System.IO.StreamReader($stream)).ReadToEnd()
        } finally { $stream.Dispose() }
    } catch { return }

    # A name counts as a whole word, as listed or as v4 wrote it in name:
    # (lower case, hyphens).
    $want = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)
    foreach ($line in [System.IO.File]::ReadAllLines($list)) {
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        $plain = $line.ToLowerInvariant().Replace('_', '-')
        $want[$line] = $plain
        $want[$plain] = $plain
    }
    $seen = @{}
    foreach ($name in $Have) { if ($name) { $seen[$name.ToLowerInvariant().Replace('_', '-')] = $true } }
    $names = @()
    # @agent-<name> is the same name.
    foreach ($word in [regex]::Split($text.Replace('@agent-', ' '), '[^A-Za-z0-9_-]+')) {
        if ($want.ContainsKey($word) -and -not $seen.ContainsKey($want[$word])) {
            $seen[$want[$word]] = $true
            $names += $word
        }
    }
    if ($names.Count -eq 0) { return }
    $shown = @($names | Select-Object -First 5) -join ', '
    if ($names.Count -gt 5) { $shown += " and $($names.Count - 5) more" }
    Write-Warn "$File names $($names.Count) retired v4 agent name(s): $shown. Those agents no longer exist; see MIGRATION_GUIDE.md. The file was not changed."
}

# True when the install belongs to the account that runs this.
function Test-OwnInstall($Path) {
    if (Test-InOwnProfile $Path) { return $true }
    if ($script:Elevated) { return $false }
    try {
        $owner = (Get-Acl -LiteralPath $Path).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        return $owner -eq [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    } catch { return $false }
}

function Test-RetiredNames {
    # The CLAUDE.md of where the deploy was started from, for the invoking
    # user's own install only.
    $project = ""
    if ($StartDir -and (Test-OwnInstall $ClaudeDir) -and
        (-not $script:Elevated -or (Test-InOwnProfile $StartDir)) -and
        (Get-FullTarget $StartDir) -ne (Get-FullTarget $ClaudeDir) -and
        -not (Test-ToolkitCheckout $StartDir)) { $project = $StartDir }
    $have = @(Get-AgentFileNames $AgentsDst)
    if ($project) { $have += @(Get-AgentFileNames (Join-Path (Join-Path $project ".claude") "agents")) }
    Test-ClaudeMd (Join-Path $ClaudeDir "CLAUDE.md") $have
    if ($project) { Test-ClaudeMd (Join-Path $project "CLAUDE.md") $have }
}

# --- The repo cache ---
# "" when only this account, SYSTEM and administrators can change an existing
# cache folder; otherwise why it is not trusted. git obeys the config and the
# hooks it finds there. (An elevated run uses no existing clone at all.)
function Get-CacheDoubt($Path) {
    if (Test-IsLink $Path) { return "it is a link" }
    if ($script:Elevated -and (Get-LinkOnTheWay $Path)) { return "it is reached through a link" }
    $trusted = @([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value, 'S-1-5-18', 'S-1-5-32-544')
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        $owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        $rules = @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
    } catch { return "its owner and permissions could not be read" }
    if ($trusted -notcontains $owner) { return "another account owns it" }
    # Write, delete, change permissions, take ownership, generic write and all.
    $writing = 0x500D0156
    foreach ($rule in $rules) {
        if ($rule.AccessControlType -ne 'Allow' -or -not ([int]$rule.FileSystemRights -band $writing)) { continue }
        # CREATOR OWNER and OWNER RIGHTS stand for the owner, checked above.
        if (($trusted + @('S-1-3-0', 'S-1-3-4')) -notcontains $rule.IdentityReference.Value) { return "another account can write to it" }
    }
    return ""
}

# Where the private folder is made. TEMP is the user's own, so its unelevated
# programs could move a folder in it aside and put theirs in its place: an
# elevated run goes where they cannot, and stops if that cannot be shown.
function Get-PrivateParent {
    if (-not $script:Elevated) { return $env:TEMP }
    # The system's own folders, asked from Windows and not read from the
    # environment. Only a run whose elevation the tests merely assume may be
    # pointed elsewhere.
    $parent = [Environment]::GetFolderPath('CommonApplicationData')
    if (-not $script:ReallyElevated -and $env:NOE_TEST_PRIVATE_PARENT) { $parent = $env:NOE_TEST_PRIVATE_PARENT }
    if (-not $parent -or -not (Test-Path -LiteralPath $parent)) { $parent = Join-Path ([Environment]::GetFolderPath('Windows')) "Temp" }
    # SYSTEM, administrators, TrustedInstaller.
    $trusted = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    # Delete a child, delete, change permissions, take ownership, generic all:
    # what lets an account move a folder in it aside. Creating is not among them.
    $moving = 0x100D0040
    $safe = $false
    try {
        if (-not (Get-LinkOnTheWay $parent)) {
            $acl = Get-Acl -LiteralPath $parent -ErrorAction Stop
            $safe = $trusted -contains $acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
            foreach ($rule in @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))) {
                if ($rule.AccessControlType -ne 'Allow' -or -not ([int]$rule.FileSystemRights -band $moving)) { continue }
                # A rule for the children only says nothing about this folder.
                if ([int]$rule.PropagationFlags -band [int][System.Security.AccessControl.PropagationFlags]::InheritOnly) { continue }
                if ($trusted -notcontains $rule.IdentityReference.Value) { $safe = $false }
            }
        }
    } catch { $safe = $false }
    if (-not $safe) {
        Write-Error "This run is elevated and cannot show that $parent is safe for its private folder (it must be no link, owned by SYSTEM, administrators or TrustedInstaller, and no other account may delete or re-permission what is in it). Nothing was deployed."
        exit 1
    }
    return $parent
}

# A new folder that nobody can have made first (its name is not
# guessable), with permissions for this account, SYSTEM and administrators only
# from the moment it exists. In an elevated run it is for SYSTEM and
# administrators alone.
function New-PrivateCache {
    $path = Join-Path (Get-PrivateParent) ("noe-cache-" + [guid]::NewGuid().ToString("N"))
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $security.SetAccessRuleProtection($true, $false)
    $inherit = [System.Security.AccessControl.InheritanceFlags]"ContainerInherit, ObjectInherit"
    $sids = @('S-1-5-18', 'S-1-5-32-544')
    if ($script:ReallyElevated) {
        # An owner can rewrite the permissions, so this account must not be it.
        $security.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
    } else {
        # Also when the tests only assume elevation: the run has to read it.
        $sids += [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    }
    foreach ($sid in $sids) {
        $security.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            (New-Object System.Security.Principal.SecurityIdentifier($sid)), 'FullControl', $inherit, 'None', 'Allow')))
    }
    if (Test-Path -LiteralPath $path) { throw "The private cache folder $path already exists." }
    if ($PSVersionTable.PSEdition -eq 'Core') {
        [System.IO.FileSystemAclExtensions]::Create((New-Object System.IO.DirectoryInfo($path)), $security)
    } else {
        [void][System.IO.Directory]::CreateDirectory($path, $security)
    }
    return $path
}

# The default cache has a predictable name. It is used only where this account
# alone can have made it; otherwise the run gets a private one.
function Select-CacheDir($Default) {
    $doubt = ""
    if (-not (Test-InOwnProfile $env:TEMP)) {
        $doubt = "TEMP ($env:TEMP) is outside this account's own profile"
    } elseif (Test-Path -LiteralPath $Default) {
        $why = Get-CacheDoubt $Default
        if ($why) { $doubt = "The repo cache $Default is not this account's alone ($why)" }
    }
    if ($doubt) {
        Write-Warn "$doubt; using a private temporary clone for this run."
    } elseif ($script:Elevated) {
        Write-Info "This run is elevated: the default cache is never reused; using a private temporary clone for this run."
    } else {
        return $Default
    }
    $script:PrivateCache = New-PrivateCache
    return (Join-Path $script:PrivateCache "repo")
}

# --- The environment of an elevated run ---
# Changes a variable of this process, to be put back when the run ends.
function Set-RunVariable($Name, $Value) {
    if (-not $script:SavedVariables.ContainsKey($Name)) { $script:SavedVariables[$Name] = [Environment]::GetEnvironmentVariable($Name) }
    [Environment]::SetEnvironmentVariable($Name, $Value)
}

function Test-OwnProfileItself($Path) {
    try { return ((Test-InOwnProfile $Path) -and (Test-UnderFolder $script:OwnProfile $Path)) } catch { return $false }
}

# git reads its settings, and the hooks they name, from where HOME or
# USERPROFILE point and from its GIT_ variables. Under 'runas /env' those are
# another account's, so an elevated run takes none of them.
function Protect-ElevatedEnvironment {
    if (-not $script:OwnProfile) {
        Write-Error "This run is elevated and its account has no profile folder: nothing is run from another's."
        exit 1
    }
    foreach ($name in @([Environment]::GetEnvironmentVariables().Keys)) {
        if ($name -like 'GIT_*' -or $name -eq 'XDG_CONFIG_HOME') { Set-RunVariable $name $null }
    }
    $foreign = @()
    if ($env:USERPROFILE -and -not (Test-OwnProfileItself $env:USERPROFILE)) { $foreign += "USERPROFILE" }
    if ($env:HOME -and -not (Test-OwnProfileItself $env:HOME)) { $foreign += "HOME" }
    if ($env:HOMEPATH -and -not (Test-OwnProfileItself "$env:HOMEDRIVE$env:HOMEPATH")) { $foreign += "HOMEPATH" }
    if ($foreign.Count -eq 0) { return }
    Write-Warn "This run is elevated and $($foreign -join ', ') is not this account's profile: using $($script:OwnProfile) for this run."
    Set-RunVariable "USERPROFILE" $script:OwnProfile
    Set-RunVariable "HOME" $script:OwnProfile
    $drive = [System.IO.Path]::GetPathRoot($script:OwnProfile).TrimEnd('\')
    Set-RunVariable "HOMEDRIVE" $drive
    Set-RunVariable "HOMEPATH" $script:OwnProfile.Substring($drive.Length)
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

# From here on, a private cache is removed however the run ends.
try {

# Before the first call to git.
if ($script:Elevated) { Protect-ElevatedEnvironment }

# An elevated run uses no existing clone, not even one the caller named.
if ($script:Elevated -and -not $RepoDirIsOurs) {
    Write-Warn "-RepoDir is not used in an elevated run: cloning afresh into a private folder."
    $script:PrivateCache = New-PrivateCache
    $RepoDir = Join-Path $script:PrivateCache "repo"
    $RepoDirIsOurs = $true
} elseif ($RepoDirIsOurs) {
    $RepoDir = Select-CacheDir $RepoDir
}
$AgentsSrc = Join-Path $RepoDir "agents"
$SkillsSrc = Join-Path $RepoDir "skills"

$RepoDir = Assert-SafeCachePath $RepoDir
$needClone = $true

$repoState = Get-GitRepoState $RepoDir

# A clone keeps the address it was made from, and an update fetches from there
# whatever -RepoUrl says now.
$otherSource = $false
if ($repoState -eq "valid") {
    $otherSource = (Invoke-Native git @("-C", $RepoDir, "config", "--get", "remote.origin.url") -Quiet).Output -cne $RepoUrl
}

if ($repoState -eq "valid" -and $otherSource -and $RepoDirIsOurs) {
    Write-Warn "The cache at $RepoDir was cloned from another address - replacing it"
} elseif ($repoState -eq "valid") {
    if ($otherSource -and $PSBoundParameters.ContainsKey('RepoUrl')) {
        Write-Warn "$RepoDir was cloned from another address than -RepoUrl. It is yours, so it is not replaced and is updated from its own."
    }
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
        Remove-Tree $RepoDir
    }
    $parent = Split-Path $RepoDir -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    Write-Info "Cloning into $RepoDir"
    # git's own messages may repeat parts of an address that holds more than
    # is shown here: not shown then.
    $shown = Get-PublicUrl $RepoUrl
    $clone = Invoke-Native git @("clone", $RepoUrl, $RepoDir) -Quiet:($shown -cne $RepoUrl)
    if ($clone.ExitCode -ne 0 -or -not (Test-GitRepo $RepoDir)) {
        Write-Error "git clone failed. Check network access and that $shown is reachable."
        exit 1
    }
}
Write-Ok "Repository synced"

function Invoke-DeployToTarget($TargetDir) {
$TargetDir = Get-FullTarget $TargetDir
$skipReason = Get-SkipReason $TargetDir
if ($skipReason) {
    Write-Banner "Target: $TargetDir"
    Write-Warn "Skipped: $skipReason."
    Write-Warn "Nothing was deployed there. Run this script as the account that owns it, without elevation."
    $script:SkippedTargets += $TargetDir
    Add-RunFailure 4
    return
}
Set-TargetPaths $TargetDir
$script:ForeignReplaced = @()
$script:OurSkillNames = @(Get-TopLevelNames $SkillsSrc)
$script:OurAgentNames = @(Get-ChildItem -Path $AgentsSrc -Recurse -Filter "*.md" -File -ErrorAction SilentlyContinue |
    ForEach-Object { Get-FrontmatterName $_.FullName } | Where-Object { $_ })
Write-Banner "Target: $script:ClaudeDir"

# Before anything in this install is changed.
$script:LocalEdited = @(Find-LocalEdits)
if ($script:LocalEdited.Count -gt 0 -and -not $KeepLocalSkills -and -not $ReplaceLocalSkills) {
    Show-LocalEdits
    $script:BlockedTargets += $TargetDir
    Add-RunFailure 5
    return
}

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
    $managedSkills = Read-Manifest $ManifestSkills
    $wipeAgents = $managedAgents -and (Test-Path $AgentsDst)
    $wipeSkills = $managedSkills -and (Test-Path $SkillsDst)
    # Both backups before anything is deleted: a failed one gives up this
    # install, which must then still be whole.
    if ($wipeAgents) { Backup-Path $AgentsDst "agents" }
    if ($wipeSkills) { Backup-Path $SkillsDst "skills" }
    if ($wipeAgents) {
        foreach ($rel in $managedAgents) {
            if (-not (Test-ManagedPath $rel)) { continue }
            $target = Join-Path $AgentsDst $rel
            if (Test-Path $target) { Remove-Tree $target }
        }
        Remove-EmptyFolders $AgentsDst
    }

    # Skills: remove only the skill directories this deploy owns.
    if ($wipeSkills) {
        foreach ($name in $managedSkills) {
            if (-not (Test-ManagedPath $name -NameOnly)) { continue }
            # Kept, or backed up and replaced where skills are copied.
            if ($script:LocalEdited -contains $name) { continue }
            $target = Join-Path $SkillsDst $name
            if (Test-Path $target) { Remove-Tree $target }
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
# What an earlier deploy installed. With no manifest, nothing here counts as
# ours: an unrecognised agent is assumed to be yours and is left in place. The
# manifest is written only after the copy, so a deploy that stops halfway never
# claims a file it did not install.
$recordedAgents = Read-Manifest $ManifestAgents
if (-not $recordedAgents) {
    $recordedAgents = @()
    Write-Info "No deploy manifest yet - installing only Nation of Elites files; anything else is left untouched"
}

# Agents retired before manifest tracking existed. Removed unconditionally
# (with a backup) because leaving them shadows the canonical replacement.
$legacyRetired = @("07_Orchestrators\Tech_Lead_Orchestrator.md")
foreach ($legacy in $legacyRetired) {
    $legacyPath = Join-Path $AgentsDst $legacy
    # Not through a linked folder: that file is not in this install.
    if ((Test-ManagedPath $legacy) -and (Test-Path $legacyPath)) {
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
                if (-not (Test-ManagedPath $rel)) { continue }
                $target = Join-Path $AgentsDst $rel
                if (Test-Path $target) {
                    Remove-Tree $target
                    Write-Info "Removed stale managed agent: $rel"
                }
            }
            Remove-EmptyFolders $AgentsDst
        }
    }
}

# A file already at one of our paths that no earlier deploy recorded is someone
# else's. Keep a copy before replacing it, and report it.
Remove-LinksInTheWay $AgentsSrc $AgentsDst "agent folder" -FoldersOnly
foreach ($rel in $newAgentList) {
    $existing = Join-Path $AgentsDst $rel
    if (Test-IsLink $existing) {
        # A link is removed as a link, so nothing is written through it.
        Remove-Link $existing
        $script:ForeignReplaced += "agent file $rel, which was a link (the link was replaced; what it pointed to was left as it was)"
        continue
    }
    if (-not (Test-Path $existing)) { continue }
    $isDirectory = Test-Path $existing -PathType Container
    if (-not $isDirectory) {
        if ($recordedAgents -contains $rel) { continue }
        if (Test-SameTree (Join-Path $AgentsSrc $rel) $existing) { continue }
    }
    Backup-Path $existing ("agent-replaced-" + (Split-Path $rel -Leaf))
    if ($isDirectory) { Remove-Tree $existing }   # a directory where the file goes
    $script:ForeignReplaced += "agent file $rel, which no earlier deploy installed (your copy is in $BackupRoot)"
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
                if (-not (Test-ManagedPath $name -NameOnly)) { continue }
                $target = Join-Path $SkillsDst $name
                if (Test-Path $target) {
                    Remove-Tree $target
                    Write-Info "Removed retired Nation of Elites skill: $name"
                }
            }
        }
    }

    # What stands at one of our names. A link or a file is someone else's; a
    # folder was judged by Find-LocalEdits before anything was changed.
    $recordedSkills = $previousSkills
    if (-not $recordedSkills) { $recordedSkills = @() }
    $keptNames = @()
    $manifestNames = @()
    foreach ($name in $newSkillList) {
        if ($name -match '[\\/]') { continue }
        $existing = Join-Path $SkillsDst $name
        $edited = $script:LocalEdited -contains $name
        if ($edited -and $KeepLocalSkills) {
            $keptNames += $name
            Write-Info "Left as it is (edited locally): skill '$name'"
            $script:KeptSkills += "skill '$name' in $SkillsDst"
            # The manifest claims it only if an earlier deploy did.
            if ($recordedSkills -contains $name) { $manifestNames += $name }
            continue
        }
        $manifestNames += $name
        if (Test-IsLink $existing) {
            # A link is removed as a link, so nothing is written through it.
            Remove-Link $existing
            $script:ForeignReplaced += "skill '$name', which was a link (the link was replaced; what it pointed to was left as it was)"
            continue
        }
        if (-not (Test-Path $existing)) { continue }
        $source = Join-Path $SkillsSrc $name
        if ((Test-Path $existing -PathType Container) -and (Test-Path -LiteralPath $source -PathType Container) -and -not $edited) {
            # The source's version or one known to be the toolkit's. One that
            # differs goes whole, so that no file of an older version stays.
            if (-not (Test-SameTree $source $existing) -and (Get-SkillPrint $existing)) { Remove-Tree $existing }
            continue
        }
        Backup-Path $existing "skill-replaced-$name"
        Remove-Tree $existing
        $why = if ($recordedSkills -contains $name) { "which was edited locally" } else { "which no earlier deploy installed" }
        $script:ForeignReplaced += "skill '$name', $why (your copy is in $BackupRoot)"
    }

    Write-Info "Installing custom Nation of Elites skills"
    if (-not (Test-Path $SkillsDst)) {
        New-Item -ItemType Directory -Force -Path $SkillsDst | Out-Null
    }
    Remove-LinksInTheWay $SkillsSrc $SkillsDst "skill entry" -Skip $keptNames
    foreach ($name in $newSkillList) {
        if ($keptNames -contains $name) { continue }
        Copy-Item -LiteralPath (Join-Path $SkillsSrc $name) -Destination $SkillsDst -Recurse -Force
    }
    Write-Manifest $ManifestSkills $manifestNames
    Write-SkillPrints $newSkillList
    Write-Ok "Custom skills installed"
} else {
    Write-Info "No custom skills found (optional)"
}

# Anthropic's official skills are opt-in. Claude Code, Cowork and the Claude
# apps already provide them on most setups (built in or as a plugin), so a
# second copy under .claude\skills lists each one twice.
if (-not $WithOfficialSkills) {
    Write-Info "Official Anthropic skills not installed (default): Claude already provides them on most setups."
    Write-Info "To add copies under $SkillsDst, re-run with -WithOfficialSkills"
} else {
    Write-Info "Installing Anthropic official skills (-WithOfficialSkills)..."
    $officialUrl = if ($env:NOE_OFFICIAL_SKILLS_URL) { $env:NOE_OFFICIAL_SKILLS_URL } else { "https://github.com/anthropics/skills.git" }
    # git obeys what it finds in the clone too. Where TEMP is not this
    # account's alone, or the run is elevated, it goes into a private folder.
    if (-not $script:PrivateCache -and ($script:Elevated -or -not (Test-InOwnProfile $env:TEMP))) {
        $script:PrivateCache = New-PrivateCache
    }
    $scratch = if ($script:PrivateCache) { $script:PrivateCache } else { $env:TEMP }
    $tempSkills = Join-Path $scratch ("anthropic-skills-" + [System.IO.Path]::GetRandomFileName())
    $added = 0
    $kept = 0
    # git reports progress on stderr, which would abort the script when called directly.
    $clone = Invoke-Native git @("clone", "--depth", "1", $officialUrl, $tempSkills) -Quiet
    if ($clone.ExitCode -ne 0 -or -not (Test-Path $tempSkills)) {
        Write-Warn "Could not clone Anthropic's skills (network issue?). No official skills were installed."
    } else {
        try {
            if (-not (Test-Path $SkillsDst)) {
                New-Item -ItemType Directory -Force -Path $SkillsDst | Out-Null
            }
            foreach ($skill in @("pdf", "docx", "pptx", "xlsx", "mcp-builder", "webapp-testing", "skill-creator", "web-artifacts-builder", "canvas-design")) {
                # Upstream keeps skills under skills\<name>; older layouts are tried too.
                $src = $null
                foreach ($cand in @(
                    (Join-Path (Join-Path $tempSkills "skills") $skill),
                    (Join-Path (Join-Path $tempSkills "document-skills") $skill),
                    (Join-Path $tempSkills $skill))) {
                    if (Test-Path (Join-Path $cand "SKILL.md")) { $src = $cand; break }
                }
                $target = Join-Path $SkillsDst $skill
                if (-not $src) {
                    Write-Warn "Official skill '$skill' not found in the upstream repo - skipped"
                } elseif (Test-Path $target) {
                    $kept++   # never overwrite a copy that is already there
                } else {
                    Copy-Item -Path $src -Destination $target -Recurse -Force
                    $added++
                }
            }
            if (($added + $kept) -eq 0) {
                Write-Warn "No official skills were installed: the upstream repo layout was not recognised"
            } else {
                Write-Ok "Official Anthropic skills: $added installed, $kept already present and left as they were"
            }
        } catch {
            Write-Warn "Copying official skills stopped after $added installed: $($_.Exception.Message)"
        }
    }
    if (Test-Path $tempSkills) { Remove-Item $tempSkills -Recurse -Force -ErrorAction SilentlyContinue }
}

# --- Overlap check, then validate this target ---
    Invoke-OverlapCheck
    Invoke-ValidateTarget
    Test-RetiredNames
    $script:DeployedTargets += $TargetDir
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
    $defs = @(Get-TreeItems $AgentsDst | Where-Object { -not $_.PSIsContainer -and $_.Name -like '*.md' } |
        Select-String -Pattern "^name:\s*$gate\s*$" -List -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Path })
    if ($defs.Count -gt 1) {
        Write-Warn "More than one file defines '$gate'; Claude Code may load the old one. Keep $(Join-Path $AgentsDst "$gate.md") and remove the rest:"
        $defs | ForEach-Object { Write-Warn "    $_" }
        $failed = $true
    }
}

# Agent count. The repo ships 2; anything above that is yours.
$count = @(Get-TreeItems $AgentsDst | Where-Object { -not $_.PSIsContainer -and $_.Name -like '*.md' }).Count
if ($count -ge 2) {
    Write-Ok "Agent definitions installed: $count (2 shipped by Nation of Elites)"
} else {
    Write-Warn "Fewer than 2 agent definitions found: $count (verify deployment)"
}

# Skills count
if (Test-Path $SkillsDst) {
    $skillCount = @(Get-TreeItems $SkillsDst | Where-Object { -not $_.PSIsContainer -and $_.Name -eq 'SKILL.md' }).Count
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
    # Not Write-Error: it ends the script at once, with exit code 1.
    Write-Host "  Validation failed - check warnings above" -ForegroundColor Red
    exit 2
}

}

# --- Target selection & deploy loop ---
$targets = @()
if ($AllHomes) {
    $homes = @(Get-ClaudeHomes)
    if ($script:Elevated) {
        # Not even looked at: a link there could lead anywhere, such as a network share.
        $all = $homes.Count
        $homes = @($homes | Where-Object { Test-InOwnProfile $_ })
        if ($homes.Count -lt $all) {
            Write-Warn "This run is elevated: $($all - $homes.Count) install location(s) outside your own profile were NOT looked at, and nothing was deployed to them."
            Write-Warn "That alone does not change the exit code. Run this script as each of those accounts, without elevation."
        }
    }
    # One that will be skipped is not probed; it is listed and reported below.
    $targets = @($homes | Where-Object { (Get-SkipReason $_) -or (Test-RealInstall $_) })
    if (-not $targets) {
        Write-Warn "-AllHomes found no existing Claude installs; falling back to $(Resolve-ClaudeDir)"
        $targets = @(Resolve-ClaudeDir)
    }
} elseif ($ClaudeDirOverride) {
    $targets = @($ClaudeDirOverride | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\', '/') } | Select-Object -Unique)
} else {
    $targets = @(Resolve-ClaudeDir)
}

# Say plainly where this is going. The failure mode this guards against is a
# deploy that "succeeded" against an install nobody actually runs.
Write-Info "Deploying to $($targets.Count) install(s):"
foreach ($t in $targets) {
    $note = if (Get-SkipReason $t) { "   (will be skipped)" } elseif (Test-RealInstall $t) { "" } else { "   (new - no Claude history here)" }
    Write-Host ("    {0}{1}" -f $t, $note)
}

foreach ($t in $targets) {
    try {
        Invoke-DeployToTarget $t
    } catch {
        # A failed backup gives up this install only; anything else ends the run.
        if ($_.Exception.Message -ne $BackupFailed) { throw }
        Write-Warn "Not deployed: the deploy to $(Get-FullTarget $t) stopped because a backup could not be written."
        Add-RunFailure 1
        $script:BackupFailures++
    }
}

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
    $verOk = if ($cv.ExitCode -eq 0 -and $verMatch) { Test-VersionOk $verMatch $MinClaudeVersion } else { $null }
    if ($null -eq $verOk) {
        Write-Info "Could not parse 'claude --version' output; skipping version check."
        $ClaudeVersionStatus = "claude version unparseable (check skipped)"
    } elseif ($verOk) {
        Write-Ok "Claude Code $verMatch is recent enough for the opus/sonnet/haiku aliases (>= $MinClaudeVersion)"
        $ClaudeVersionStatus = "Claude Code $verMatch OK (>= $MinClaudeVersion)"
    } else {
        Write-Warn "Claude Code $verMatch is older than ${MinClaudeVersion}: 'sonnet'/'opus'/'haiku' aliases (agents and per-call model: haiku) will run on older models until you update (run: claude update)"
        $ClaudeVersionStatus = "WARN: Claude Code $verMatch < ${MinClaudeVersion} (run: claude update)"
    }
} else {
    Write-Info "Claude Code CLI not found on PATH; skipping version check (need >= $MinClaudeVersion for the sonnet/opus/haiku aliases)."
    $ClaudeVersionStatus = "claude CLI not found (version check skipped)"
}

# Node, for the release-cycle skill's scope lock. The version is printed only
# when a whole line of the answer has the expected shape. An elevated run does not
# look for node.
$nodeFound = "none"
$nodeOk = $false
if (-not $script:Elevated -and (Get-Command node -ErrorAction SilentlyContinue)) {
    $nv = Invoke-Native node @("--version") -Quiet
    $nodeFound = "an unreadable version"
    if ($nv.ExitCode -eq 0 -and $nv.Output -cmatch '(?m)^v([0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6})(-[^\x00-\x1F\x7F-\x9F]*)?\r?$') {
        $nodeFound = "v$($Matches[1])"
        $nodeOk = Test-VersionOk $Matches[1] $MinNodeVersion
    }
}
if ($script:Elevated) {
    Write-Info "An elevated run does not look for Node. The release-cycle skill's scope lock needs Node $($MinNodeVersion.Major) or later on the PATH."
} elseif ($nodeOk) {
    Write-Ok "Node $nodeFound is recent enough for the release-cycle skill's scope lock (>= $($MinNodeVersion.Major))"
} else {
    Write-Warn "Node $($MinNodeVersion.Major) or later is not on the PATH (found: $nodeFound). The release-cycle skill's scope lock needs it there before Claude Code starts: install Node, then restart Claude Code. Everything else in the toolkit works without it."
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
        $sonnetId = if ($env:CLAUDE_CODE_USE_BEDROCK) { "global.anthropic.claude-sonnet-5-6" } else { "claude-sonnet-5-6" }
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
        Write-Info "Add: `$env:ANTHROPIC_DEFAULT_OPUS_MODEL = 'claude-opus-5-6'  (persist with: setx ANTHROPIC_DEFAULT_OPUS_MODEL claude-opus-5-6)"
        $pinMissing = $true
    }
    $ProviderPinStatus = if ($pinMissing) { "WARN: provider ($($providers -join ', ')) missing model pin(s); see warnings above" } else { "provider ($($providers -join ', ')) model pins set" }
}

# --- 8. Done ---
Write-Banner "Installation Complete"
Write-Host ""
foreach ($t in $script:DeployedTargets) { Write-Info "Deployed: $t (agents and skills)" }
foreach ($kept in $script:KeptSkills) { Write-Warn "Kept as edited locally: $kept" }
Write-Info "Claude Code version: $ClaudeVersionStatus"
Write-Info "Provider model pins: $ProviderPinStatus"
if ($script:OverlapTotal -eq 0) {
    Write-Info "Overlap check: clean"
} else {
    Write-Warn "Overlap check: $($script:OverlapTotal) overlap(s) reported above"
}
Write-Host ""
Write-Info "Works with both Claude Code CLI and VS Code extension."
Write-Info "Run 'claude doctor' to verify your Claude Code installation."
Write-Host ""

# Last, so the deploy above always completes.
if ($script:SkippedTargets.Count -gt 0) {
    Write-Host "Not deployed (see `"Skipped`" above): $($script:SkippedTargets -join '; ')"
}
if ($script:BackupFailures -gt 0 -or $script:BlockedTargets.Count -gt 0) {
    Write-Host "Not every install was deployed: see `"Not deployed`" above"
}
if ($script:RunFailure -ne 0) { exit $script:RunFailure }
if ($Strict -and $script:OverlapTotal -gt 0) {
    Write-Host "-Strict: $($script:OverlapTotal) overlap(s) found"
    exit 3
}
} finally {
    if ($script:PrivateCache) { Remove-Tree $script:PrivateCache }
    foreach ($name in @($script:SavedVariables.Keys)) { [Environment]::SetEnvironmentVariable($name, $script:SavedVariables[$name]) }
}
