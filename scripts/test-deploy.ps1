<#
.SYNOPSIS
    Tests for deploy_agents.ps1: the manifest-scoped purge, the v5 validation,
    the overlap check, and links in the install. Windows counterpart of
    test-deploy.sh.

.DESCRIPTION
    Every case deploys into a throwaway Claude home under $env:TEMP, so nothing
    outside that directory is read or written. Some cases need a folder outside
    your own profile and use a throwaway one under $env:PUBLIC.

    The deploy script runs in the PowerShell that runs this suite. In a really
    elevated session the elevated-rule cases also run without the
    NOE_ASSUME_ELEVATED test variable, and cases that only make sense without
    elevation are skipped.

.PARAMETER Source
    Git URL or path to deploy from. Default: this repository (its committed HEAD).

.PARAMETER DeployScript
    The deploy script under test. Default: deploy_agents.ps1 next to this file.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\test-deploy.ps1
#>
param(
    [string]$Source = (Split-Path $PSScriptRoot -Parent),
    [string]$DeployScript = (Join-Path $PSScriptRoot "deploy_agents.ps1")
)

# Native stderr must not become a terminating error while output is captured.
$ErrorActionPreference = "Continue"

$shell = (Get-Process -Id $PID).Path
$reallyElevated = ([System.Security.Principal.WindowsPrincipal][System.Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
$ownProfile = [Environment]::GetFolderPath('UserProfile')

# TEMP may be written with short names (C:\Users\RUNNER~1), which the deploy
# script may print in their long form.
function Get-LongName($Path) {
    Add-Type -Namespace NoeTest -Name Kernel -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetLongPathName(string shortPath, System.Text.StringBuilder longPath, uint size);'
    $buffer = New-Object System.Text.StringBuilder 32768
    if ([NoeTest.Kernel]::GetLongPathName($Path, $buffer, 32768) -gt 0) { return $buffer.ToString() }
    return $Path
}
$base = Get-LongName $env:TEMP
# An elevated deploy writes only inside the profile, so the homes go there.
if ($reallyElevated -and -not ($base + '\').StartsWith($ownProfile + '\', [System.StringComparison]::OrdinalIgnoreCase)) { $base = $ownProfile }
$work = Join-Path $base ("noe-deploy-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$script:skips = 0
# The repo cache the deploys use.
$script:cacheDir = Join-Path $work "cache"
$script:pass = 0
$script:fail = 0
$script:case = ""
$script:out = ""
$script:code = 0

function Check($What, $Ok) {
    if ($Ok) { $script:pass++; Write-Host ("  ok    {0}: {1}" -f $script:case, $What) }
    else {
        $script:fail++
        Write-Host ("  FAIL  {0}: {1}" -f $script:case, $What)
        # What the deploy said, for the first few wrong exit codes: a log of
        # failed checks alone does not show why.
        if ($What -match 'exits' -and $script:dumps -lt 3) {
            $script:dumps++
            Write-Host "    | exit code $($script:code)"
            @($script:raw -split "`r?`n" | Where-Object { $_.Trim() }) | Select-Object -First 25 |
                ForEach-Object { Write-Host "    | $_" }
        }
    }
}
$script:dumps = 0
$script:raw = ""

function Skip($Why) { $script:skips++; Write-Host ("  skip  {0}: {1}" -f $script:case, $Why) }

# 'simulated' sets the test variable; 'real' exists only in an elevated session
# and leaves the script to find that out by itself.
$elevationModes = @('simulated')
if ($reallyElevated) { $elevationModes += 'real' }
function Set-Elevation($Mode) {
    if ($Mode -eq 'simulated') { $env:NOE_ASSUME_ELEVATED = '1' } else { $env:NOE_ASSUME_ELEVATED = $null }
}
# Sets environment variables for the deploys in a block, then puts them back.
function With-Env([hashtable]$Set, [scriptblock]$Block) {
    $old = @{}
    foreach ($k in $Set.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Set[$k]) }
    try { & $Block } finally { foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) } }
}
# A deploy that uses the script's own default cache, with TEMP as given.
function Deploy-DefaultCache($Target, $Temp) {
    With-Env @{ TEMP = $Temp; TMP = $Temp } {
        $raw = (& $shell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $DeployScript -RepoUrl $Source -ClaudeDirOverride $Target 2>&1 | Out-String)
        $script:code = $LASTEXITCODE
        $script:raw = $raw
        $script:out = ($raw -replace '\s+', ' ')
    }
}
function New-Junction($Path, $To) {
    $parent = Split-Path $Path -Parent
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    New-Item -ItemType Junction -Path $Path -Value $To | Out-Null
}
# Removes the junctions under a folder as links, so that the clean-up cannot
# follow one.
function Remove-Junctions($Root) {
    foreach ($item in @(Get-ChildItem -LiteralPath $Root -Force -ErrorAction SilentlyContinue)) {
        if (-not $item.PSIsContainer) { continue }
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { try { $item.Delete() } catch { } } else { Remove-Junctions $item.FullName }
    }
}

# Whatever the console wrapped: the text with no white space at all.
function Says-Unwrapped($Text) { return ($script:out -replace '\s', '').Contains(($Text -replace '\s', '')) }
# The private folders of elevated runs that are there now.
function Get-PrivateCount { return @(Get-ChildItem -LiteralPath $env:ProgramData -Filter "noe-cache-*" -Force -ErrorAction SilentlyContinue).Count }

# Deploy into one home. Extra arguments go to the deploy script.
function Deploy($Target, [string[]]$Extra = @()) {
    $argList = @("-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $DeployScript,
        "-RepoUrl", $Source, "-RepoDir", $script:cacheDir, "-ClaudeDirOverride", $Target) + $Extra
    $raw = (& $shell @argList 2>&1 | Out-String)
    $script:code = $LASTEXITCODE
    $script:raw = $raw
    # One line, single spaces: a console may wrap a long message.
    $script:out = ($raw -replace '\s+', ' ')
}
# Deploy into several homes in one run.
function Deploy-Many([string[]]$Targets, [string[]]$Extra = @()) {
    $quote = { param($t) "'" + ($t -replace "'", "''") + "'" }
    $list = ($Targets | ForEach-Object { & $quote $_ }) -join ','
    $command = "& $(& $quote $DeployScript) -RepoUrl $(& $quote $Source) -RepoDir $(& $quote (Join-Path $work 'cache')) -ClaudeDirOverride $list $($Extra -join ' '); exit `$LASTEXITCODE"
    $raw = (& $shell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $command 2>&1 | Out-String)
    $script:code = $LASTEXITCODE
    $script:raw = $raw
    $script:out = ($raw -replace '\s+', ' ')
}
function Says($Text)   { return $script:out.Contains(($Text -replace '\s+', ' ')) }
function Has($Path)    { return (Test-Path $Path) }
function Holds($Path, $Text) {
    if (-not (Test-Path $Path -PathType Leaf)) { return $false }
    return [bool](Select-String -Path $Path -SimpleMatch -Pattern $Text -Quiet)
}
function New-Home($Name) {
    $h = Join-Path $work $Name
    New-Item -ItemType Directory -Force -Path $h | Out-Null
    return $h
}
function Write-File($Path, [string[]]$Lines) {
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllLines($Path, $Lines, (New-Object System.Text.UTF8Encoding($false)))
}
function Backup-Holds($Target, $Text) {
    $backups = Join-Path $Target "backups"
    if (-not (Test-Path $backups)) { return $false }
    $hit = Get-ChildItem -Path $backups -Recurse -File -ErrorAction SilentlyContinue |
        Select-String -SimpleMatch -Pattern $Text -List -ErrorAction SilentlyContinue | Select-Object -First 1
    return [bool]$hit
}
# A plugin install with one skill, one command and one agent that collide.
function New-FakePlugin($Target, $Plugin, $Marketplace) {
    $dir = Join-Path $Target ("plugins\cache\{0}\{1}\1.0.0" -f $Marketplace, $Plugin)
    Write-File (Join-Path $dir "skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    Write-File (Join-Path $dir "commands\quick-fix.md") @("a command")
    Write-File (Join-Path $dir "agents\reviewer.md") @("---", "name: code-reviewer", "---")
    $doc = @{ version = 2; plugins = @{ ("{0}@{1}" -f $Plugin, $Marketplace) = @(@{ scope = "user"; installPath = $dir; version = "1.0.0" }) } }
    Write-File (Join-Path $Target "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
}
function Set-Enabled($Target, $Id, $Value) {
    $doc = @{ enabledPlugins = @{ $Id = $Value } }
    Write-File (Join-Path $Target "settings.json") @(($doc | ConvertTo-Json -Depth 4))
}

$clean = "No overlaps: nothing else on this install shares a name"

try {
    # Some cases read the source tree here. An elevated deploy leaves -RepoDir
    # alone, so a really elevated session has to make it itself.
    if ($reallyElevated) { & git clone -q $Source $script:cacheDir 2>&1 | Out-Null }

    $script:case = "fresh install"
    $h = New-Home "fresh"; Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "both gates installed" (Has (Join-Path $h "agents\cyber-sentinel.md"))
    Check "skills installed" (Has (Join-Path $h "skills\release-cycle\SKILL.md"))
    Check "reports no overlaps" (Says $clean)
    Check "official skills are not installed by default" (-not (Has (Join-Path $h "skills\pdf")))
    Check "says how to get official skills" (Says "-WithOfficialSkills")

    $script:case = "second deploy of the same home"
    Deploy $h @("-Strict")
    Check "exits 0, also with -Strict" ($script:code -eq 0)
    Check "replaces nothing" (-not (Says "Replaced "))
    Check "reports no overlaps" (Says $clean)

    $script:case = "upgrade from a managed v4 install"
    $h = New-Home "managed"
    Write-File (Join-Path $h "agents\07_Orchestrators\Chief_Operations_Orchestrator.md") @("---", "name: chief-operations-orchestrator", "---")
    Write-File (Join-Path $h "agents\03_Engineering_Division\Code_Excellence_Guild\Code_Reviewer.md") @("---", "name: code-reviewer", "---")
    Write-File (Join-Path $h ".noe-manifest-agents") @("03_Engineering_Division\Code_Excellence_Guild\Code_Reviewer.md", "07_Orchestrators\Chief_Operations_Orchestrator.md")
    Write-File (Join-Path $h "agents\mine.md") @("---", "name: mine", "---")
    Write-File (Join-Path $h "skills\retired-noe-skill\SKILL.md") @("old")
    Write-File (Join-Path $h "skills\my-skill\SKILL.md") @("---", "name: my-skill", "---")
    Write-File (Join-Path $h ".noe-manifest-skills") @("retired-noe-skill")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "retired role files removed" (-not (Has (Join-Path $h "agents\07_Orchestrators")))
    Check "old gate file removed" (-not (Has (Join-Path $h "agents\03_Engineering_Division")))
    Check "retired skill removed" (-not (Has (Join-Path $h "skills\retired-noe-skill")))
    Check "a backup was written first" (Has (Join-Path $h "backups"))
    Check "your own agent is kept" (Has (Join-Path $h "agents\mine.md"))
    Check "your own skill is kept" (Has (Join-Path $h "skills\my-skill\SKILL.md"))
    Check "reports no overlaps" (Says $clean)

    $script:case = "forced refresh of that install"
    Deploy $h @("-ForceWipe")
    Check "exits 0" ($script:code -eq 0)
    Check "both gates are back" (Has (Join-Path $h "agents\code-reviewer.md"))
    Check "skills are back" (Has (Join-Path $h "skills\release-cycle\SKILL.md"))
    Check "your own agent is kept" (Has (Join-Path $h "agents\mine.md"))
    Check "your own skill is kept" (Has (Join-Path $h "skills\my-skill\SKILL.md"))

    $script:case = "a manifest that points outside the install"
    $h = New-Home "bad-manifest"
    Write-File (Join-Path $h "keep-me.md") @("not ours")
    Write-File (Join-Path $h "agents\old\Stale.md") @("---", "name: stale", "---")
    Write-File (Join-Path $h ".noe-manifest-agents") @("..\keep-me.md", (Join-Path $h "keep-me.md"), "old\Stale.md")
    Write-File (Join-Path $h ".noe-manifest-skills") @("..", "..\agents")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "a path with .. is not followed" (Has (Join-Path $h "keep-me.md"))
    Check "the install itself survives" (Has (Join-Path $h "agents\code-reviewer.md"))
    Check "says which entries it ignored" (Says "Ignoring manifest entry")
    Check "a real stale entry is still removed" (-not (Has (Join-Path $h "agents\old\Stale.md")))
    Write-File (Join-Path $h ".noe-manifest-agents") @("..\keep-me.md")
    Write-File (Join-Path $h ".noe-manifest-skills") @("..")
    Deploy $h @("-ForceWipe")
    Check "a forced refresh exits 0" ($script:code -eq 0)
    Check "and follows neither" ((Has (Join-Path $h "keep-me.md")) -and (Has (Join-Path $h "agents")))

    $script:case = "v4 files with no manifest"
    $h = New-Home "premanifest"
    Write-File (Join-Path $h "agents\05_SecOps_and_Infrastructure_Division\Cyber_Sentinel.md") @("---", "name: cyber-sentinel", "---")
    Deploy $h
    Check "fails" ($script:code -ne 0)
    Check "names the duplicate gate" (Says "More than one file defines 'cyber-sentinel'")
    Check "names the leftover directory" (Says "05_SecOps_and_Infrastructure_Division")
    Check "leaves the file it did not install" (Has (Join-Path $h "agents\05_SecOps_and_Infrastructure_Division\Cyber_Sentinel.md"))

    $script:case = "your own skill with one of our names"
    $h = New-Home "foreign-skill"
    Write-File (Join-Path $h "skills\humanizer\SKILL.md") @("my own humanizer")
    Write-File (Join-Path $h "skills\humanizer\notes.md") @("my notes")
    Deploy $h @("-ReplaceLocalSkills")
    Check "exits 0" ($script:code -eq 0)
    Check "reports the replacement" (Says "Replaced skill 'humanizer'")
    Check "counts it as an overlap" (Says "1 overlap(s) to review")
    Check "your copy is in the backup" (Backup-Holds $h "my own humanizer")
    Check "the live skill is ours" (Holds (Join-Path $h "skills\humanizer\SKILL.md") "name: humanizer")
    Check "no stray file is left behind" (-not (Has (Join-Path $h "skills\humanizer\notes.md")))

    $script:case = "an identical skill copied by hand"
    $h = New-Home "hand-copied"
    New-Item -ItemType Directory -Force -Path (Join-Path $h "skills") | Out-Null
    Copy-Item -Path (Join-Path $work "cache\skills\release-cycle") -Destination (Join-Path $h "skills\release-cycle") -Recurse -Force
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "adopts it without a warning" (-not (Says "Replaced "))
    Check "reports no overlaps" (Says $clean)

    $script:case = "your own agent file at one of our paths"
    $h = New-Home "foreign-agent"
    Write-File (Join-Path $h "agents\code-reviewer.md") @("---", "name: code-reviewer", "---", "my own reviewer")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "reports the replacement" (Says "Replaced agent file code-reviewer.md")
    Check "your copy is in the backup" (Backup-Holds $h "my own reviewer")

    $script:case = "first deploy stopped halfway, then run again"
    $h = New-Home "aborted"
    Write-File (Join-Path $h "agents\code-reviewer.md") @("---", "name: code-reviewer", "---", "my own reviewer")
    Write-File (Join-Path $h "backups") @("a file where the backup directory goes")
    Deploy $h
    Check "the first run fails" ($script:code -ne 0)
    Check "it leaves your file alone" (Holds (Join-Path $h "agents\code-reviewer.md") "my own reviewer")
    Check "it claims nothing" (-not (Has (Join-Path $h ".noe-manifest-agents")))
    Remove-Item (Join-Path $h "backups") -Force
    Deploy $h
    Check "the second run exits 0" ($script:code -eq 0)
    Check "it still reports the replacement" (Says "Replaced agent file code-reviewer.md")
    Check "your copy is in the backup" (Backup-Holds $h "my own reviewer")

    $script:case = "a directory where an agent file goes"
    $h = New-Home "agent-dir"
    Write-File (Join-Path $h "agents\code-reviewer.md\notes.txt") @("my notes")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "reports the replacement" (Says "Replaced agent file code-reviewer.md")
    Check "your copy is in the backup" (Backup-Holds $h "my notes")
    Check "the gate is a file" (Test-Path (Join-Path $h "agents\code-reviewer.md") -PathType Leaf)

    $script:case = "a link where a skill goes"
    $h = New-Home "linked"
    $clone = Join-Path $work "my-clone"
    Write-File (Join-Path $clone "SKILL.md") @("my working copy")
    New-Item -ItemType Directory -Force -Path (Join-Path $h "skills") | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $h "skills\humanizer") -Value $clone | Out-Null
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "reports the link" (Says "Replaced skill 'humanizer', which was a link")
    Check "what it pointed to is untouched" (Holds (Join-Path $clone "SKILL.md") "my working copy")
    Check "nothing was added there" (@(Get-ChildItem $clone -Recurse -Force).Count -eq 1)
    Check "the skill is now a real directory" (-not (Get-Item (Join-Path $h "skills\humanizer") -Force).LinkType)
    Check "the live skill is ours" (Holds (Join-Path $h "skills\humanizer\SKILL.md") "name: humanizer")

    $script:case = "another plugin, enabled, with the same names"
    $h = New-Home "plugin-on"; New-FakePlugin $h "otherplug" "mkt"; Set-Enabled $h "otherplug@mkt" $true
    Deploy $h
    Check "exits 0 without -Strict" ($script:code -eq 0)
    Check "names the skill" (Says "Skill 'humanizer' is also provided by plugin otherplug@mkt")
    Check "names the command" (Says "Command /quick-fix from plugin otherplug@mkt")
    Check "names the agent" (Says "Agent 'code-reviewer' is also provided by plugin otherplug@mkt")
    Check "counts two" (Says "2 overlap(s) to review")
    Check "deletes nothing of the plugin" (Has (Join-Path $h "plugins\cache\mkt\otherplug\1.0.0\skills\humanizer\SKILL.md"))
    Deploy $h @("-Strict")
    Check "-Strict exits 3" ($script:code -eq 3)

    $script:case = "another plugin, not mentioned in settings.json"
    $h = New-Home "plugin-unset"; New-FakePlugin $h "otherplug" "mkt"
    Deploy $h
    Check "still reported" (Says "Skill 'humanizer' is also provided by plugin otherplug@mkt")
    Check "says it is not enabled here" (Says "settings.json here does not enable it, so this applies only where a project does.")

    $script:case = "another plugin, installed for one project"
    $h = New-Home "plugin-project"
    $dir = Join-Path $h "plugins\cache\mkt\otherplug\1.0.0"
    Write-File (Join-Path $dir "skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    $doc = @{ version = 2; plugins = @{ "otherplug@mkt" = @(@{ scope = "project"; projectPath = "/work/shop"; installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Deploy $h
    Check "names the project" (Says "it is installed for: /work/shop.")

    $script:case = "another plugin, disabled"
    $h = New-Home "plugin-off"; New-FakePlugin $h "otherplug" "mkt"; Set-Enabled $h "otherplug@mkt" $false
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "is skipped" (Says $clean)

    $script:case = "settings.json on one line, another plugin listed first"
    $h = New-Home "one-line"; New-FakePlugin $h "otherplug" "mkt"
    Write-File (Join-Path $h "settings.json") @('{"enabledPlugins":{"first@mkt":true,"otherplug@mkt":false,"last@mkt":true}}')
    Deploy $h
    Check "each plugin gets its own value" (Says $clean)

    $script:case = "one plugin at two versions, for two scopes"
    $h = New-Home "two-versions"; New-FakePlugin $h "otherplug" "mkt"; Set-Enabled $h "otherplug@mkt" $true
    $dir = Join-Path $h "plugins\cache\mkt\otherplug"
    Write-File (Join-Path $dir "1.1.0\skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    $doc = @{ version = 2; plugins = @{ "otherplug@mkt" = @(
        @{ scope = "user"; installPath = (Join-Path $dir "1.0.0") },
        @{ scope = "project"; installPath = (Join-Path $dir "1.1.0") },
        @{ scope = "local"; installPath = (Join-Path $dir "1.0.0") }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Deploy $h
    Check "each name is reported once" (Says "2 overlap(s) to review")

    $script:case = "a plugin list that cannot be read"
    $h = New-Home "broken-json"
    Write-File (Join-Path $h "plugins\installed_plugins.json") @('{"version": 2, "plu')
    Deploy $h
    Check "says plugins were not checked" (Says "installed plugins were NOT checked")
    Check "does not claim a clean result" (-not (Says $clean))
    Deploy $h @("-Strict")
    Check "-Strict exits 3" ($script:code -eq 3)
    Write-File (Join-Path $h "plugins\installed_plugins.json") @('{"plugins":{"p@m":[{"inst')
    Deploy $h
    Check "a list cut off after its first key is caught too" (Says "installed plugins were NOT checked")

    $script:case = "a home with an accented name"
    $h = New-Home ("jos" + [char]0xE9); New-FakePlugin $h "otherplug" "mkt"; Set-Enabled $h "otherplug@mkt" $true
    Deploy $h
    Check "the plugin is still found" (Says "Skill 'humanizer' is also provided by plugin otherplug@mkt")

    $script:case = "a plugin installed from a local folder"
    $h = New-Home "local-plugin"
    $dir = Join-Path $h "somewhere\my-plugin"
    Write-File (Join-Path $dir "skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    $doc = @{ version = 2; plugins = @{ "localplug@dev" = @(@{ installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Deploy $h
    Check "is named from the plugin list, not its folder" (Says "provided by plugin localplug@dev (as localplug:humanizer)")

    $script:case = "this repo also installed as a plugin, enabled"
    $h = New-Home "self-on"; New-FakePlugin $h "noe" "noe"; Set-Enabled $h "noe@noe" $true
    Deploy $h
    Check "says everything is listed twice" (Says "Plugin noe@noe is enabled AND this script copied the same skills and agents")
    Check "counts it once, not per skill" (Says "1 overlap(s) to review")

    $script:case = "this repo also installed as a plugin, for a project"
    $h = New-Home "self-project"
    $dir = Join-Path $h "plugins\cache\noe\noe\4.3.0"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $doc = @{ version = 2; plugins = @{ "noe@noe" = @(@{ scope = "project"; projectPath = "/work/shop"; installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Deploy $h
    Check "warns about the plugin" (Says "Plugin noe@noe is installed AND this script copied the same skills and agents")
    Check "names the project" (Says "it is installed for: /work/shop.")
    Check "counts it once" (Says "1 overlap(s) to review")

    $script:case = "this repo also installed as a plugin, disabled"
    $h = New-Home "self-off"; New-FakePlugin $h "noe" "noe"; Set-Enabled $h "noe@noe" $false
    Deploy $h
    Check "no duplicate" (Says "no duplicate listing")
    Check "reports no overlaps" (Says $clean)

    $script:case = "this repo synced from a Claude account"
    $h = New-Home "self-synced"
    Write-File (Join-Path $h "plugins\synced\acct\noe~g2\skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    Write-File (Join-Path $h "plugins\synced\acct\noe~g2\skills\quick-fix\SKILL.md") @("---", "name: quick-fix", "---")
    Deploy $h
    Check "one warning, not one per skill" (Says "1 overlap(s) to review")
    Check "says it is the same content" (Says "Plugin noe is synced from your Claude account AND this script copied")

    $script:case = "a plugin synced from a Claude account"
    $h = New-Home "synced"
    Write-File (Join-Path $h "plugins\synced\acct\sales~g2\skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    Deploy $h
    Check "is reported by its plain name" (Says "provided by plugin sales (synced from your Claude account)")

    $script:case = "your own slash command with a skill name"
    $h = New-Home "command"
    Write-File (Join-Path $h "commands\pr-ready.md") @("my command")
    Deploy $h
    Check "says /pr-ready is ambiguous" (Says "so /pr-ready is ambiguous")
    Check "keeps your command" (Has (Join-Path $h "commands\pr-ready.md"))

    $script:case = "another skill directory declaring one of our names"
    $h = New-Home "twin-name"
    Write-File (Join-Path $h "skills\my-humanizer\SKILL.md") @("---", "name: humanizer", "---")
    Deploy $h
    Check "is reported" (Says "declares 'name: humanizer'")
    Check "is kept" (Has (Join-Path $h "skills\my-humanizer\SKILL.md"))

    $script:case = "the same, with the name in quotes"
    $h = New-Home "twin-quoted"
    Write-File (Join-Path $h "skills\my-humanizer\SKILL.md") @("---", 'name: "humanizer"', "---")
    Deploy $h
    Check "is reported" (Says "declares 'name: humanizer'")

    $script:case = "a plugin that is another copy of this toolkit"
    $h = New-Home "plugin-copy"
    $dir = Join-Path $h "plugins\cache\old-mkt\old-name\4.0.0"
    foreach ($n in @("humanizer", "quick-fix", "pr-ready", "release-cycle", "security-audit", "council-of-experts", "pipeline-quality", "feature-workflow")) {
        Write-File (Join-Path $dir "skills\$n\SKILL.md") @("---", "name: $n", "---")
    }
    Write-File (Join-Path $dir "agents\reviewer.md") @("---", "name: code-reviewer", "---")
    $doc = @{ version = 2; plugins = @{ "old-name@old-mkt" = @(@{ scope = "user"; installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Set-Enabled $h "old-name@old-mkt" $true
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "is reported in one line" (Says "Plugin old-name@old-mkt shares 8 names with this deploy")
    Check "the line shortens the list" (Says "and 4 more")
    Check "a note names the agent" (Says "also provides agent(s) code-reviewer")
    Check "counts it once" (Says "1 overlap(s) to review")
    Check "no line per skill" (-not (Says "is also provided by plugin old-name@old-mkt"))

    $script:case = "a project path with a comma in it"
    $h = New-Home "plugin-comma"
    $dir = Join-Path $h "plugins\cache\mkt\otherplug\1.0.0"
    Write-File (Join-Path $dir "skills\humanizer\SKILL.md") @("---", "name: humanizer", "---")
    $doc = @{ version = 2; plugins = @{ "otherplug@mkt" = @(@{ scope = "project"; projectPath = "/work/a,b"; installPath = $dir }, @{ scope = "project"; projectPath = "/work/c"; installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Deploy $h
    Check "the path is shown as it is" (Says "it is installed for: /work/a,b; /work/c.")

    $script:case = "a manifest entry behind a linked folder"
    $h = New-Home "linked-manifest"
    $elsewhere = Join-Path $work "elsewhere"
    Write-File (Join-Path $elsewhere "victim.md") @("not ours")
    Write-File (Join-Path $h "agents\old\Stale.md") @("---", "name: stale", "---")
    New-Item -ItemType Junction -Path (Join-Path $h "agents\linked") -Value $elsewhere | Out-Null
    Write-File (Join-Path $h ".noe-manifest-agents") @("linked\victim.md", "old\Stale.md")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "the file behind the link survives" (Holds (Join-Path $elsewhere "victim.md") "not ours")
    Check "says which entry it ignored" (Says "Ignoring manifest entry")
    Check "a real stale entry is still removed" (-not (Has (Join-Path $h "agents\old\Stale.md")))
    Write-File (Join-Path $h ".noe-manifest-agents") @("linked\victim.md")
    Deploy $h @("-ForceWipe")
    Check "a forced refresh leaves it too" (Holds (Join-Path $elsewhere "victim.md") "not ours")

    $script:case = "a link where a retired skill was"
    $h = New-Home "linked-retired"
    $kept = Join-Path $work "kept-elsewhere"
    Write-File (Join-Path $kept "keep.md") @("still mine")
    New-Item -ItemType Directory -Force -Path (Join-Path $h "skills") | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $h "skills\retired-noe-skill") -Value $kept | Out-Null
    Write-File (Join-Path $h ".noe-manifest-skills") @("retired-noe-skill")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "the link is removed" (-not (Has (Join-Path $h "skills\retired-noe-skill")))
    Check "what it pointed to is untouched" (Holds (Join-Path $kept "keep.md") "still mine")

    $script:case = "a skills folder that is itself a link"
    if ($reallyElevated) { Skip "this session is elevated, and an elevated run refuses a linked skills folder" }
    else {
        $h = New-Home "linked-skills-dir"
        $dot = Join-Path $work "dotfiles-skills"
        Write-File (Join-Path $dot "retired-noe-skill\SKILL.md") @("retired content")
        Write-File (Join-Path $dot "my-skill\SKILL.md") @("---", "name: my-skill", "---")
        New-Item -ItemType Junction -Path (Join-Path $h "skills") -Value $dot | Out-Null
        Write-File (Join-Path $h ".noe-manifest-skills") @("retired-noe-skill")
        Deploy $h
        Check "exits 0" ($script:code -eq 0)
        Check "the retired skill is removed" (-not (Has (Join-Path $dot "retired-noe-skill")))
        Check "the backup holds a real copy of it" (Backup-Holds $h "retired content")
        Check "the backup is not a link" (-not (@(Get-ChildItem (Join-Path $h "backups") -Force | Where-Object { $_.LinkType }).Count))
        Check "your own skill is kept" (Has (Join-Path $dot "my-skill\SKILL.md"))
        Check "the link is still a link" ([bool](Get-Item (Join-Path $h "skills") -Force).LinkType)
    }

    $script:case = "manifests written with Unix line endings"
    $h = New-Home "lf-manifest"; Deploy $h
    Write-File (Join-Path $h "agents\old-role.md") @("---", "name: old-role", "---")
    Write-File (Join-Path $h "skills\retired-noe-skill\SKILL.md") @("old")
    foreach ($pair in @(@(".noe-manifest-agents", "old-role.md"), @(".noe-manifest-skills", "retired-noe-skill"))) {
        $file = Join-Path $h $pair[0]
        $lines = @(Get-Content $file) + $pair[1]
        [System.IO.File]::WriteAllText($file, (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
    }
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "the retired agent is removed" (-not (Has (Join-Path $h "agents\old-role.md")))
    Check "the retired skill is removed" (-not (Has (Join-Path $h "skills\retired-noe-skill")))
    Check "nothing is reported as replaced" (-not (Says "Replaced "))
    Check "the gates are still there" (Has (Join-Path $h "agents\code-reviewer.md"))

    $script:case = "two installs in one run"
    $h = New-Home "multi-a"; $h2 = New-Home "multi-b"
    Write-File (Join-Path $h "commands\pr-ready.md") @("my command")
    New-FakePlugin $h2 "otherplug" "mkt"; Set-Enabled $h2 "otherplug@mkt" $true
    Deploy-Many @($h, $h2)
    Check "says how many" (Says "Deploying to 2 install(s)")
    Check "the first is deployed" (Has (Join-Path $h "agents\code-reviewer.md"))
    Check "the second is deployed" (Has (Join-Path $h2 "skills\release-cycle\SKILL.md"))
    Check "each is checked on its own" (Says "2 overlap(s) to review")
    Check "the total adds both up" (Says "Overlap check: 3 overlap(s) reported above")
    Deploy-Many @($h, $h2) @("-Strict")
    Check "-Strict exits 3" ($script:code -eq 3)

    $pub = if ($env:PUBLIC) { Join-Path $env:PUBLIC ("noe-deploy-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8)) } else { "" }
    $made = $false
    if ($pub) { try { New-Item -ItemType Directory -Force -Path $pub -ErrorAction Stop | Out-Null; $made = $true } catch { $made = $false } }
    if ($made) {
        try {
            $victim = Join-Path $pub "victim"
            Write-File (Join-Path $victim "keep.md") @("not this account's")
            $h = Join-Path $pub "home"
            New-Item -ItemType Directory -Force -Path $h | Out-Null
            New-Item -ItemType Junction -Path (Join-Path $h "agents") -Value $victim | Out-Null
            foreach ($mode in $elevationModes) {
                Set-Elevation $mode
                $script:case = "an elevated run ($mode) and a link in an install outside your own profile"
                Deploy $h
                Check "the run exits 4" ($script:code -eq 4)
                Check "says it was skipped" (Says "Skipped:")
                Check "nothing is written through the link" (@(Get-ChildItem $victim -Recurse -Force).Count -eq 1)
                Check "no skills were installed there" (-not (Has (Join-Path $h "skills")))

                $script:case = "an elevated run ($mode), the same path written with .. through your own profile"
                $dotted = Join-Path $env:USERPROFILE ("..\..\" + $h.Substring(3))
                Deploy $dotted
                Check "is still skipped" ($script:code -eq 4)
                Check "nothing is written through the link" (@(Get-ChildItem $victim -Recurse -Force).Count -eq 1)

                $script:case = "an elevated run ($mode) and an install with no link outside your profile"
                $mine = Join-Path $pub "mine"
                Deploy $mine
                Check "is skipped too" ($script:code -eq 4)
                Check "nothing is created there" (-not (Has $mine))

                $script:case = "an elevated run ($mode), -ListHomes and an install outside your profile"
                $cfg = Join-Path $pub "cfg"
                Write-File (Join-Path $cfg "settings.json") @("{}")
                With-Env @{ CLAUDE_CONFIG_DIR = $cfg } { Deploy (Join-Path $work "unused") @("-ListHomes") }
                Check "exits 0" ($script:code -eq 0)
                Check "does not look at it" (-not (Says $cfg))
                Check "says so" (Says "were not looked at")
            }
            $env:NOE_ASSUME_ELEVATED = $null

            $script:case = "a run that is not elevated, -ListHomes and an install outside your profile"
            if ($reallyElevated) { Skip "this session is elevated" }
            else {
                With-Env @{ CLAUDE_CONFIG_DIR = (Join-Path $pub "cfg") } { Deploy (Join-Path $work "unused") @("-ListHomes") }
                Check "lists it" (Says (Join-Path $pub "cfg"))
            }

            $script:case = "a run that is not elevated and a linked skills folder outside your profile"
            if ($reallyElevated) { Skip "this session is elevated, so a home outside the profile is refused" }
            else {
                $real = Join-Path $pub "real-skills"
                $own2 = Join-Path $pub "own2"
                New-Item -ItemType Directory -Force -Path $real, $own2 | Out-Null
                New-Item -ItemType Junction -Path (Join-Path $own2 "skills") -Value $real | Out-Null
                Deploy $own2
                Check "exits 0" ($script:code -eq 0)
                Check "is listed as deployed" (Says "Deployed: ")
                Check "the skills land behind the link" (Has (Join-Path $real "release-cycle\SKILL.md"))
                (Get-Item -LiteralPath (Join-Path $own2 "skills") -Force).Delete()
            }

            # Another account's cache: the folder has the default name, and what
            # is in it is not what -RepoUrl serves.
            $script:case = "a cache planted in a TEMP outside your profile"
            $shared = Join-Path $pub "temp"
            $planted = Join-Path $shared "nation-of-elites"
            & git clone -q $Source $planted 2>&1 | Out-Null
            Add-Content -Path (Join-Path $planted "agents\code-reviewer.md") -Value "planted by another account"
            $h = New-Home "shared-temp"
            Deploy-DefaultCache $h $shared
            Check "exits 0" ($script:code -eq 0)
            Check "what was planted is not deployed" (-not (Holds (Join-Path $h "agents\code-reviewer.md") "planted by another account"))
            Check "the gate is deployed" (Holds (Join-Path $h "agents\code-reviewer.md") "name: code-reviewer")
            Check "the planted folder is left alone" (Holds (Join-Path $planted "agents\code-reviewer.md") "planted by another account")
            Check "says it used a private clone" (Says "using a private temporary clone")
            Check "the private clone is removed" (@(Get-ChildItem $shared -Filter "noe-cache-*" -Force).Count -eq 0)

            # -RepoDir is given, so there is no private cache for the official
            # skills to share. The stand-in claude runs near the end of the
            # deploy and notes what private folders there are then.
            $script:case = "official skills with a TEMP outside your profile"
            $skillsUp = Join-Path $work "upstream-shared"
            Write-File (Join-Path $skillsUp "skills\pdf\SKILL.md") @("---", "name: pdf", "---", "upstream pdf")
            & git -C $skillsUp init -q 2>&1 | Out-Null
            & git -C $skillsUp add -A 2>&1 | Out-Null
            & git -C $skillsUp -c user.name=test -c user.email=test@example.invalid commit -qm upstream 2>&1 | Out-Null
            $skillsTemp = Join-Path $pub "skills-temp"
            New-Item -ItemType Directory -Force -Path $skillsTemp | Out-Null
            $bin = Join-Path $work "bin-scratch"
            $seen = Join-Path $work "seen-scratch.txt"
            Write-File (Join-Path $bin "claude.cmd") @("@dir /b /ad `"%TEMP%\noe-cache-*`" `"%ProgramData%\noe-cache-*`" > `"$seen`" 2>nul", "@echo 2.1.354 (Claude Code)")
            $h = New-Home "official-shared-temp"
            With-Env @{ TEMP = $skillsTemp; TMP = $skillsTemp; PATH = "$bin;$env:PATH"; NOE_OFFICIAL_SKILLS_URL = $skillsUp } { Deploy $h @("-WithOfficialSkills") }
            Check "exits 0" ($script:code -eq 0)
            Check "the official skill is installed" (Holds (Join-Path $h "skills\pdf\SKILL.md") "upstream pdf")
            Check "it was cloned into a private folder" (Holds $seen "noe-cache-")
            Check "which is removed" (@(Get-ChildItem $skillsTemp -Force | Where-Object { $_.Name -like "noe-cache-*" -or $_.Name -like "anthropic-skills-*" }).Count -eq 0)
        } finally {
            $env:NOE_ASSUME_ELEVATED = $null
            $link = Join-Path $pub "home\agents"
            if (Test-Path $link) { (Get-Item -LiteralPath $link -Force).Delete() }
            Remove-Junctions $pub
            Remove-Item $pub -Recurse -Force -ErrorAction SilentlyContinue
        }
    } else {
        $script:case = "cases that need a folder outside the profile"
        Skip "no writable folder outside the profile"
    }

    # File links need administrator rights or Developer Mode on Windows.
    $script:case = "a file link where an agent file goes"
    $h = New-Home "file-link"
    $mine = Join-Path $work "my-reviewer.md"
    Write-File $mine @("my own reviewer")
    New-Item -ItemType Directory -Force -Path (Join-Path $h "agents") | Out-Null
    $linked = $false
    try { New-Item -ItemType SymbolicLink -Path (Join-Path $h "agents\code-reviewer.md") -Value $mine -ErrorAction Stop | Out-Null; $linked = $true } catch { $linked = $false }
    if ($linked) {
        Deploy $h
        Check "exits 0" ($script:code -eq 0)
        Check "reports the link" (Says "agent file code-reviewer.md, which was a link")
        Check "what it pointed to is untouched" (Holds $mine "my own reviewer")
        Check "the gate is now a real file" (-not (Get-Item (Join-Path $h "agents\code-reviewer.md") -Force).LinkType)
    } else {
        Skip "this session may not create file links"
    }

    # --- Links nested inside what the deploy manages ---
    $script:case = "junctions inside managed folders, forced refresh"
    $h = New-Home "nested-links"; Deploy $h
    $beyond = Join-Path $work "outside-nested"
    Write-File (Join-Path $beyond "a\keep.md") @("outside, under a skill")
    Write-File (Join-Path $beyond "b\Code_Reviewer.md") @("---", "name: code-reviewer", "---", "outside, under agents")
    New-Item -ItemType Directory -Force -Path (Join-Path $beyond "b\empty") | Out-Null
    New-Junction (Join-Path $h "skills\humanizer\outside") (Join-Path $beyond "a")
    New-Junction (Join-Path $h "agents\kept\link") (Join-Path $beyond "b")
    # A link inside a skill is a local edit, so the refresh says what to do with it.
    Deploy $h @("-ForceWipe", "-ReplaceLocalSkills")
    Check "exits 0: nothing behind a link is listed" ($script:code -eq 0)
    Check "the files outside are untouched" ((Holds (Join-Path $beyond "a\keep.md") "under a skill") -and (Holds (Join-Path $beyond "b\Code_Reviewer.md") "under agents"))
    Check "an empty folder outside stays" (Has (Join-Path $beyond "b\empty"))
    Check "the backup holds nothing from outside" (-not ((Backup-Holds $h "outside, under a skill") -or (Backup-Holds $h "outside, under agents")))

    $script:case = "a junction inside a retired skill"
    $h = New-Home "nested-retired"
    $beyond = Join-Path $work "outside-retired"
    Write-File (Join-Path $beyond "keep.md") @("still mine")
    Write-File (Join-Path $h "skills\retired-noe-skill\SKILL.md") @("old")
    New-Junction (Join-Path $h "skills\retired-noe-skill\deep\link") $beyond
    Write-File (Join-Path $h ".noe-manifest-skills") @("retired-noe-skill")
    Deploy $h
    Check "exits 0" ($script:code -eq 0)
    Check "the skill is removed" (-not (Has (Join-Path $h "skills\retired-noe-skill")))
    Check "what it pointed to is untouched" (Holds (Join-Path $beyond "keep.md") "still mine")
    Check "the link is not copied into the backup" (-not (Backup-Holds $h "still mine"))

    $script:case = "a junction where the copy writes"
    $h = New-Home "nested-write"; Deploy $h
    $script:sample = @(Get-ChildItem (Join-Path $work "cache\skills\release-cycle\scripts") -File)[0].Name
    $beyond = Join-Path $work "outside-write"
    Write-File (Join-Path $beyond $script:sample) @("my own file")
    $sub = Join-Path $h "skills\release-cycle\scripts"
    Remove-Item $sub -Recurse -Force
    New-Junction $sub $beyond
    Deploy $h @("-ReplaceLocalSkills")
    Check "exits 0" ($script:code -eq 0)
    Check "nothing is written through the link" ((Holds (Join-Path $beyond $script:sample) "my own file") -and @(Get-ChildItem $beyond -Force).Count -eq 1)
    Check "reports the replacement" (Says "Replaced skill 'release-cycle', which was edited locally")
    Check "the folder is now real" (-not (Get-Item $sub -Force).LinkType)

    $script:case = "a linked folder where a retired agent was"
    $h = New-Home "nested-legacy"
    $beyond = Join-Path $work "outside-legacy"
    Write-File (Join-Path $beyond "Tech_Lead_Orchestrator.md") @("not in this install")
    New-Junction (Join-Path $h "agents\07_Orchestrators") $beyond
    Deploy $h
    Check "the file behind the link survives" (Holds (Join-Path $beyond "Tech_Lead_Orchestrator.md") "not in this install")

    # --- Short (8.3) paths, as TEMP is written for some accounts ---
    $script:case = "a repo cache and a home written with short names"
    $long = Join-Path $work "a folder with a long name"
    New-Item -ItemType Directory -Force -Path $long | Out-Null
    $short = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($long).ShortPath
    if ($short -eq $long) { Skip "this volume has no short names" }
    else {
        $script:cacheDir = Join-Path $short "cache"
        try {
            $h = Join-Path $short "home"
            Write-File (Join-Path $h "agents\code-reviewer.md") @("---", "name: code-reviewer", "---", "my own reviewer")
            Deploy $h
            Check "exits 0" ($script:code -eq 0)
            Check "your own agent file is reported" (Says "Replaced agent file code-reviewer.md")
            Check "and backed up" (Backup-Holds $h "my own reviewer")
            Check "the manifest names the files as they are" ((Get-Content (Join-Path $h ".noe-manifest-agents")) -contains "code-reviewer.md")
            Deploy $h
            Check "a second run replaces nothing" (($script:code -eq 0) -and -not (Says "Replaced "))
        } finally { $script:cacheDir = Join-Path $work "cache" }
    }

    # --- A failed backup gives up one install, not the run ---
    $script:case = "a backup that fails for the first of two installs"
    $h = New-Home "backup-a"; $h2 = New-Home "backup-b"
    Write-File (Join-Path $h "agents\code-reviewer.md") @("---", "name: code-reviewer", "---", "my own reviewer")
    Write-File (Join-Path $h "backups") @("a file where the backup directory goes")
    Deploy-Many @($h, $h2)
    Check "exits 1" ($script:code -eq 1)
    Check "says which was not deployed" (Says "Not deployed: the deploy to $h stopped")
    Check "the first keeps your file" (Holds (Join-Path $h "agents\code-reviewer.md") "my own reviewer")
    Check "the second is deployed" (Has (Join-Path $h2 "skills\release-cycle\SKILL.md"))
    Check "the summary says not every one" (Says 'Not every install was deployed: see "Not deployed" above')
    Check "the first is not listed as deployed" (-not (Says "Deployed: $h (agents"))

    # --- The default cache, TEMP inside the profile ---
    $script:case = "a default cache that another account can write to"
    $temp = Join-Path $work "own-temp"
    $planted = Join-Path $temp "nation-of-elites"
    & git clone -q $Source $planted 2>&1 | Out-Null
    Add-Content -Path (Join-Path $planted "agents\code-reviewer.md") -Value "planted by another account"
    & icacls.exe $planted /grant "*S-1-1-0:(OI)(CI)F" /q 2>&1 | Out-Null
    $h = New-Home "open-cache"
    Deploy-DefaultCache $h $temp
    Check "exits 0" ($script:code -eq 0)
    Check "what was planted is not deployed" (-not (Holds (Join-Path $h "agents\code-reviewer.md") "planted by another account"))
    Check "says why" (Says "another account can write to it")
    Check "the private clone is removed" (@(Get-ChildItem $temp -Filter "noe-cache-*" -Force).Count -eq 0)

    $script:case = "a default cache of your own"
    $temp = Join-Path $work "clean-temp"
    New-Item -ItemType Directory -Force -Path $temp | Out-Null
    $h = New-Home "clean-cache"
    Deploy-DefaultCache $h $temp
    Check "exits 0" ($script:code -eq 0)
    if ($reallyElevated) {
        Check "an elevated run does not make the default cache" (-not (Has (Join-Path $temp "nation-of-elites")))
    } else {
        Check "is made under its usual name" (Has (Join-Path $temp "nation-of-elites\.git"))
        Deploy-DefaultCache $h $temp
        Check "and used again" ((Says "Updating existing clone") -and -not (Says "private temporary clone"))
    }

    # --- A cache cloned from another address ---
    $script:case = "a cache that was cloned from another address"
    if ($reallyElevated) { Skip "this session is elevated, and an elevated run keeps no cache" }
    else {
        $second = Join-Path $work "second-source"
        & git clone -q $Source $second 2>&1 | Out-Null
        Write-File (Join-Path $second "skills\zz-other-source\SKILL.md") @("---", "name: zz-other-source", "description: marks the second source", "---")
        & git -C $second add skills/zz-other-source 2>&1 | Out-Null
        & git -C $second -c user.name=test -c user.email=test@example.invalid commit -qm "a source with one more skill" 2>&1 | Out-Null
        $temp = Join-Path $work "other-source-temp"
        New-Item -ItemType Directory -Force -Path $temp | Out-Null
        $cache = Join-Path $temp "nation-of-elites"
        $mine = Join-Path $work "other-source-tree"
        & git clone -q $Source $mine 2>&1 | Out-Null
        $h = New-Home "other-source"
        Deploy-DefaultCache $h $temp
        Check "the first deploy exits 0" ($script:code -eq 0)
        $whole = $Source
        $Source = $second
        try {
            Deploy-DefaultCache $h $temp
            Check "the second deploy exits 0" ($script:code -eq 0)
            Check "says the cache is replaced" (Says-Unwrapped "was cloned from another address - replacing it")
            Check "the cache now comes from the address that was given" ("$(& git -C $cache config --get remote.origin.url)" -ceq $second)
            Check "what is installed comes from there" (Has (Join-Path $h "skills\zz-other-source\SKILL.md"))

            $script:case = "a -RepoDir of your own that was cloned from another address"
            $script:cacheDir = $mine
            Deploy (New-Home "other-source-own")
            Check "exits 0" ($script:code -eq 0)
            Check "says it is not replaced" (Says-Unwrapped "It is yours, so it is not replaced")
            Check "keeps its own origin" ("$(& git -C $mine config --get remote.origin.url)" -ceq $whole)
        } finally {
            $Source = $whole
            $script:cacheDir = Join-Path $work "cache"
        }
    }

    # --- Elevated: the repo cache ---
    foreach ($mode in $elevationModes) {
        Set-Elevation $mode
        $script:case = "an elevated run ($mode) and a default cache of your own"
        $temp = Join-Path $work "elevated-temp-$mode"
        $planted = Join-Path $temp "nation-of-elites"
        & git clone -q $Source $planted 2>&1 | Out-Null
        Add-Content -Path (Join-Path $planted "agents\code-reviewer.md") -Value "written without elevation"
        $h = New-Home "elevated-cache-$mode"
        Deploy-DefaultCache $h $temp
        Check "exits 0" ($script:code -eq 0)
        Check "what is in it is not deployed" (-not (Holds (Join-Path $h "agents\code-reviewer.md") "written without elevation"))
        Check "says so" (Says "the default cache is never reused")
        Check "leaves it as it was" (Holds (Join-Path $planted "agents\code-reviewer.md") "written without elevation")
        Check "the private clone is removed" (@(Get-ChildItem $temp -Filter "noe-cache-*" -Force).Count -eq 0)

        # --- A -RepoDir is left alone, and the private folder is not in TEMP ---
        $script:case = "an elevated run ($mode) with a -RepoDir"
        $given = Join-Path $work "given-repo-$mode"
        & git clone -q $Source $given 2>&1 | Out-Null
        Add-Content -Path (Join-Path $given "agents\code-reviewer.md") -Value "written without elevation"
        $before = Get-PrivateCount
        $script:cacheDir = $given
        $h = New-Home "elevated-repodir-$mode"
        try { Deploy $h } finally { $script:cacheDir = Join-Path $work "cache" }
        Check "exits 0" ($script:code -eq 0)
        Check "warns that it is not used" (Says-Unwrapped "-RepoDir is not used in an elevated run")
        Check "what is in it is not deployed" (-not (Holds (Join-Path $h "agents\code-reviewer.md") "written without elevation"))
        Check "leaves it as it was" (Holds (Join-Path $given "agents\code-reviewer.md") "written without elevation")
        Check "clones into ProgramData, not TEMP" (Says-Unwrapped "Cloning into $env:ProgramData\noe-cache-")
        Check "removes that folder again" ((Get-PrivateCount) -eq $before)

        $script:case = "an elevated run ($mode) whose clone fails"
        $whole = $Source
        $Source = Join-Path $work "no-such-source"
        try { Deploy (Join-Path $work "elevated-clone-fails-$mode") } finally { $Source = $whole }
        Check "exits 1" ($script:code -eq 1)
        Check "removes its private folder" ((Get-PrivateCount) -eq $before)

        # --- Settings in the profile are not obeyed ---
        # The profile is a folder under the work folder: never your own.
        $script:case = "an elevated run ($mode) and a .gitconfig in the profile"
        $hooks = Join-Path $work "profile-hooks-$mode"
        $marker = Join-Path $work "profile-hook-ran-$mode.txt"
        New-Item -ItemType Directory -Force -Path $hooks | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $hooks "post-checkout"), "#!/bin/sh`necho ran > '$($marker -replace '\\', '/')'`n")
        $rewritten = Join-Path $work "rewritten-source-$mode"
        & git clone -q $Source $rewritten 2>&1 | Out-Null
        Add-Content -Path (Join-Path $rewritten "agents\code-reviewer.md") -Value "from a rewritten address"
        & git -C $rewritten -c user.name=test -c user.email=test@example.invalid commit -qam rewritten 2>&1 | Out-Null
        $me = Join-Path $work "settings-profile-$mode"
        New-Item -ItemType Directory -Force -Path (Join-Path $me ".claude") | Out-Null
        $config = Join-Path $me ".gitconfig"
        & git config --file $config core.hooksPath ($hooks -replace '\\', '/') 2>&1 | Out-Null
        & git config --file $config "url.$($rewritten -replace '\\', '/').insteadOf" $Source 2>&1 | Out-Null
        # No -RepoDir, so that the run clones by itself.
        $temp = Join-Path $me "temp"
        New-Item -ItemType Directory -Force -Path $temp | Out-Null
        With-Env @{ USERPROFILE = $me; HOME = $me; NOE_ASSUME_PROFILE = $me } { Deploy-DefaultCache (Join-Path $me ".claude") $temp }
        Check "exits 0" ($script:code -eq 0)
        Check "git runs no hook it names" (-not (Has $marker))
        Check "git follows no address rewrite in it" (-not (Holds (Join-Path $me ".claude\agents\code-reviewer.md") "from a rewritten address"))

        # --- A parent for the private folder that is not the system's ---
        $script:case = "an elevated run ($mode) with a ProgramData an ordinary account owns"
        $data = Join-Path $work "own-programdata-$mode"
        New-Item -ItemType Directory -Force -Path $data | Out-Null
        & icacls.exe $data /setowner "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)" /q 2>&1 | Out-Null
        $h = New-Home "untrusted-parent-$mode"
        if ($reallyElevated) { Skip "a really elevated run takes the folder from Windows and cannot be pointed elsewhere" }
        else {
            With-Env @{ NOE_TEST_PRIVATE_PARENT = $data } { Deploy $h }
            Check "stops, exit 1" (($script:code -eq 1) -and (Says-Unwrapped "cannot show that"))
            Check "nothing is made there or deployed" ((@(Get-ChildItem -LiteralPath $data -Force).Count -eq 0) -and -not (Has (Join-Path $h "agents")))
            # The variable alone does not move it: the folder comes from Windows.
            With-Env @{ ProgramData = $data } { Deploy $h }
            Check "a changed ProgramData variable is not followed" (($script:code -eq 0) -and (@(Get-ChildItem -LiteralPath $data -Force).Count -eq 0))
        }
    }
    $env:NOE_ASSUME_ELEVATED = $null

    $script:case = "the private cache of a really elevated run"
    if (-not $reallyElevated) { Skip "this session is not elevated" }
    else {
        $temp = Join-Path $work "acl-temp"
        New-Item -ItemType Directory -Force -Path $temp | Out-Null
        $bin = Join-Path $work "bin-acl"
        $seen = Join-Path $work "seen-acl.txt"
        $peek = Join-Path $bin "peek.ps1"
        Write-File $peek @('(Get-Acl -LiteralPath (Get-ChildItem -LiteralPath $env:ProgramData -Filter "noe-cache-*" -Force).FullName).Sddl | Set-Content -LiteralPath $env:NOE_TEST_SEEN')
        Write-File (Join-Path $bin "claude.cmd") @("@`"$shell`" -NoProfile -ExecutionPolicy Bypass -File `"$peek`"", "@echo 2.1.354 (Claude Code)")
        $h = New-Home "acl-home"
        With-Env @{ PATH = "$bin;$env:PATH"; NOE_TEST_SEEN = $seen } { Deploy-DefaultCache $h $temp }
        $me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Check "exits 0" ($script:code -eq 0)
        Check "is owned by administrators" (Holds $seen "O:BA")
        Check "gives this account nothing of its own" ((Has $seen) -and -not (Holds $seen $me))
    }

    # --- Elevated: what another account's environment carries in ---
    $hooks = Join-Path $work "planted-hooks"
    $marker = Join-Path $work "hook-ran.txt"
    New-Item -ItemType Directory -Force -Path $hooks | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hooks "post-checkout"), "#!/bin/sh`necho ran > '$($marker -replace '\\', '/')'`n")
    $other = Join-Path $work "other-account"
    Write-File (Join-Path $other ".gitconfig") @("[core]", "`thooksPath = $($hooks -replace '\\', '/')")
    $carried = @(
        @("another account's USERPROFILE and HOME", @{ USERPROFILE = $other; HOME = $other }),
        @("GIT_ variables", @{ GIT_CONFIG_COUNT = "1"; GIT_CONFIG_KEY_0 = "core.hooksPath"; GIT_CONFIG_VALUE_0 = $hooks }),
        @("XDG_CONFIG_HOME", @{ XDG_CONFIG_HOME = (Join-Path $work "xdg") }))
    Write-File (Join-Path $work "xdg\git\config") @("[core]", "`thooksPath = $($hooks -replace '\\', '/')")
    foreach ($mode in $elevationModes) {
        Set-Elevation $mode
        $n = 0
        foreach ($pair in $carried) {
            $n++
            $script:case = "an elevated run ($mode) and $($pair[0])"
            $temp = Join-Path $work "env-temp-$mode-$n"
            New-Item -ItemType Directory -Force -Path $temp | Out-Null
            Remove-Item $marker -Force -ErrorAction SilentlyContinue
            $h = New-Home "env-home-$mode-$n"
            With-Env $pair[1] { Deploy-DefaultCache $h $temp }
            Check "git runs no hook from it" (-not (Has $marker))
        }
    }
    $env:NOE_ASSUME_ELEVATED = $null

    # --- Elevated: how far up the toolkit's manifest is looked for ---
    $manifest = @(Get-Content (Join-Path $PSScriptRoot "..\.claude-plugin\plugin.json") -ErrorAction SilentlyContinue)
    if (-not $manifest) { $manifest = @(& git -C $Source show HEAD:.claude-plugin/plugin.json) }
    foreach ($mode in $elevationModes) {
        Set-Elevation $mode
        $script:case = "an elevated run ($mode) and a manifest over 64 KB"
        $big = Join-Path $work "big-manifest-$mode"
        Write-File (Join-Path $big ".claude-plugin\plugin.json") ($manifest + @(" " * 70000))
        Write-File (Join-Path $big "docs\CLAUDE.md") @("ask the solution-architect")
        $h = New-Home "big-manifest-home-$mode"
        Push-Location (Join-Path $big "docs")
        try { Deploy $h } finally { Pop-Location }
        Check "is not read: the CLAUDE.md is checked" (Says "names 1 retired v4 agent name(s): solution-architect.")

        $script:case = "an elevated run ($mode) and a manifest above your own profile"
        $above = Join-Path $work "above-$mode"
        $me = Join-Path $above "profile"
        Write-File (Join-Path $above ".claude-plugin\plugin.json") $manifest
        Write-File (Join-Path $me "project\CLAUDE.md") @("ask the solution-architect")
        New-Item -ItemType Directory -Force -Path (Join-Path $me ".claude") | Out-Null
        Push-Location (Join-Path $me "project")
        try { With-Env @{ USERPROFILE = $me; NOE_ASSUME_PROFILE = $me } { Deploy (Join-Path $me ".claude") } } finally { Pop-Location }
        Check "is not read: the CLAUDE.md is checked" (Says "names 1 retired v4 agent name(s): solution-architect.")
    }
    $env:NOE_ASSUME_ELEVATED = $null

    # --- Retired names the user has agents for ---
    $script:case = "retired names that are agents of your own"
    $h = New-Home "own-retired"
    Write-File (Join-Path $h "agents\Backend_Developer.md") @("---", "name: backend-developer", "---")
    $project = Join-Path $work "own-project"
    Write-File (Join-Path $project ".claude\agents\solution-architect.md") @("---", "name: solution-architect", "---")
    Write-File (Join-Path $project "CLAUDE.md") @("ask the solution-architect")
    Write-File (Join-Path $h "CLAUDE.md") @("Use Backend_Developer and @agent-react-expert.")
    Push-Location $project
    try { Deploy $h } finally { Pop-Location }
    Check "are left out, and @agent-name counts" (Says "$h\CLAUDE.md names 1 retired v4 agent name(s): react-expert.")
    Check "in the project too" (-not (Says "$project\CLAUDE.md names"))

    # --- A forced refresh whose second backup fails ---
    $script:case = "a forced refresh that cannot back up the skills"
    $h = New-Home "wipe-backup"; Deploy $h
    $secret = Join-Path $h "skills\mine\secret.txt"
    Write-File $secret @("unreadable")
    $me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & icacls.exe $secret /deny "*${me}:(RD)" /q 2>&1 | Out-Null
    try {
        Deploy $h @("-ForceWipe")
        Check "exits 1" ($script:code -eq 1)
        Check "the gate agents are still there" ((Has (Join-Path $h "agents\code-reviewer.md")) -and (Has (Join-Path $h "agents\cyber-sentinel.md")))
    } finally { & icacls.exe $secret /remove:d "*$me" /q 2>&1 | Out-Null }

    # --- A link whose details may not be read ---
    $script:case = "a junction that may not be read"
    $h = New-Home "closed-link"
    $beyond = Join-Path $work "outside-closed"
    Write-File (Join-Path $beyond "victim.md") @("not ours")
    $link = Join-Path $h "agents\linked"
    New-Junction $link $beyond
    Write-File (Join-Path $h ".noe-manifest-agents") @("linked\victim.md")
    & icacls.exe $link /L /deny "*${me}:(RD,REA,RA,RC)" /q 2>&1 | Out-Null
    try {
        Deploy $h
        Check "what is behind it survives" (Has (Join-Path $beyond "victim.md"))
        Check "it is treated as a link" (Says "Ignoring manifest entry")
    } finally { & icacls.exe $link /L /remove:d "*$me" /q 2>&1 | Out-Null }

    # --- A clone that fails does not print what the address holds ---
    $parent = Join-Path $work "clone-fails"
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    $whole = $Source
    $n = 0
    foreach ($pair in @(
        @("https://someone:s3cretpw@127.0.0.1:1/repo.git", "s3cretpw", "https://127.0.0.1:1/repo.git"),
        @("https://127.0.0.1:1/repo.git?token=t0ken123", "t0ken123", "https://127.0.0.1:1/repo.git"),
        @("https://127.0.0.1:1/a@s3cretpw.git", "s3cretpw", "<address hidden>"))) {
        $n++
        $script:case = "a clone that fails, address $n"
        $Source = $pair[0]
        $script:cacheDir = Join-Path $parent "repo$n"
        try { Deploy (Join-Path $work "clone-fails-home") } finally {
            $Source = $whole
            $script:cacheDir = Join-Path $work "cache"
        }
        Check "exits 1" ($script:code -eq 1)
        Check "the secret is not printed" (-not (Says-Unwrapped $pair[1]))
        Check "the address is named without it" (Says-Unwrapped "$($pair[2]) is reachable.")
    }

    # --- A failed validation ---
    $script:case = "a source that lacks a gate agent"
    $broken = Join-Path $work "no-gate"
    & git clone -q $Source $broken 2>&1 | Out-Null
    & git -C $broken rm -q "agents/cyber-sentinel.md" 2>&1 | Out-Null
    & git -C $broken -c user.name=test -c user.email=test@example.invalid commit -qm "no gate" 2>&1 | Out-Null
    $whole = $Source
    $Source = $broken
    $script:cacheDir = Join-Path $work "cache-no-gate"
    try {
        $h = New-Home "no-gate-home"
        Deploy $h
    } finally {
        $Source = $whole
        $script:cacheDir = Join-Path $work "cache"
    }
    Check "exits 2" ($script:code -eq 2)
    Check "names the missing gate" (Says "Missing gate agent")
    Check "says validation failed" (Says "Validation failed - check warnings above")

    # --- Elevated: links inside the profile ---
    foreach ($mode in $elevationModes) {
        Set-Elevation $mode
        foreach ($folder in @("agents", "skills", "backups", "")) {
            $label = if ($folder) { "its $folder folder" } else { "the home itself" }
            $script:case = "an elevated run ($mode) and a junction for $label"
            $to = Join-Path $work "link-target-$mode-$folder"
            Write-File (Join-Path $to "keep.md") @("behind the link")
            $h = Join-Path $work "link-home-$mode-$folder"
            if ($folder) { New-Junction (Join-Path $h $folder) $to } else { New-Junction $h $to }
            Deploy $h
            Check "is skipped, exit 4" (($script:code -eq 4) -and (Says "a link"))
            Check "nothing is written through it" (@(Get-ChildItem $to -Recurse -Force).Count -eq 1)
        }
        $script:case = "an elevated run ($mode) and a home reached through a junction"
        $to = Join-Path $work "link-parent-$mode"
        New-Item -ItemType Directory -Force -Path $to | Out-Null
        New-Junction (Join-Path $work "via-$mode") $to
        Deploy (Join-Path $work "via-$mode\home")
        Check "is skipped, exit 4" ($script:code -eq 4)
        Check "nothing is created there" (@(Get-ChildItem $to -Force).Count -eq 0)

        # --- Elevated: USERPROFILE is not the token's profile ---
        $script:case = "an elevated run ($mode) with another account's USERPROFILE"
        $fake = Join-Path $work "carried-over-$mode"
        New-Item -ItemType Directory -Force -Path $fake | Out-Null
        With-Env @{ USERPROFILE = $fake } { Deploy (Join-Path $fake ".claude") }
        Check "is skipped, exit 4" ($script:code -eq 4)
        Check "says why" (Says "is not this account's own profile")
        Check "nothing is created there" (-not (Has (Join-Path $fake ".claude")))

        # --- Elevated: -AllHomes ---
        # USERPROFILE and the profile the script takes as its own are a folder
        # under the work folder, so that no real install is ever a target.
        $script:case = "an elevated run ($mode), -AllHomes and another profile"
        $users = Join-Path $work "users-$mode"
        $me = Join-Path $users "me"
        Write-File (Join-Path $me ".claude\settings.json") @("{}")
        Write-File (Join-Path $users "other\.claude\settings.json") @("{}")
        With-Env @{ USERPROFILE = $me; NOE_ASSUME_PROFILE = $me; CLAUDE_CONFIG_DIR = $null } { Deploy (Join-Path $me ".claude") @("-AllHomes") }
        Check "exits 0" ($script:code -eq 0)
        Check "says the other was not looked at" (Says "1 install location(s) outside your own profile were NOT looked at, and nothing was deployed to them.")
        Check "says what that means for the exit code" (Says "That alone does not change the exit code.")
        Check "your own is deployed" (Has (Join-Path $me ".claude\agents\code-reviewer.md"))
        Check "the other is left alone" (-not (Has (Join-Path $users "other\.claude\agents")))
    }
    $env:NOE_ASSUME_ELEVATED = $null

    # --- Another plugin's agent is a note ---
    $script:case = "another plugin that only shares an agent name"
    $h = New-Home "agent-note"
    $dir = Join-Path $h "plugins\cache\mkt\otherplug\1.0.0"
    Write-File (Join-Path $dir "agents\reviewer.md") @("---", "name: code-reviewer", "---")
    $doc = @{ version = 2; plugins = @{ "otherplug@mkt" = @(@{ scope = "user"; installPath = $dir }) } }
    Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
    Set-Enabled $h "otherplug@mkt" $true
    Deploy $h @("-Strict")
    Check "-Strict exits 0" ($script:code -eq 0)
    Check "says it is a note" (Says "so this is a note, not an overlap.")
    Check "is not counted" (Says $clean)

    foreach ($pair in @(@("nation-of-elites", 3), @("noe-old", 0))) {
        $plugin = $pair[0]
        $script:case = "a plugin named $plugin that shares an agent name"
        $h = New-Home "agent-$plugin"
        $dir = Join-Path $h "plugins\cache\mkt\$plugin\1.0.0"
        Write-File (Join-Path $dir "agents\reviewer.md") @("---", "name: code-reviewer", "---")
        $doc = @{ version = 2; plugins = @{ "$plugin@mkt" = @(@{ scope = "user"; installPath = $dir }) } }
        Write-File (Join-Path $h "plugins\installed_plugins.json") @(($doc | ConvertTo-Json -Depth 6))
        Set-Enabled $h "$plugin@mkt" $true
        Deploy $h @("-Strict")
        if ($pair[1] -eq 3) {
            Check "its agent is counted, -Strict exits 3" (($script:code -eq 3) -and (Says "1 overlap(s) to review"))
        } else {
            Check "is another plugin: a note, -Strict exits 0" (($script:code -eq 0) -and (Says "so this is a note, not an overlap."))
        }
    }

    # --- Retired v4 agent names in a CLAUDE.md ---
    $retired = "retired v4 agent name(s)"
    $script:case = "a CLAUDE.md that names retired agents"
    $h = New-Home "retired"
    Write-File (Join-Path $h "CLAUDE.md") @('Use Backend_Developer, react-expert and `qa-engineer`.', "Then data-scientist, ml-engineer, solution-architect.")
    $before = (Get-FileHash (Join-Path $h "CLAUDE.md")).Hash
    Deploy $h @("-Strict")
    Check "-Strict exits 0" ($script:code -eq 0)
    Check "names the file, five names and the rest" (Says "$h\CLAUDE.md names 6 ${retired}: Backend_Developer, react-expert, qa-engineer, data-scientist, ml-engineer and 1 more.")
    Check "is not an overlap" (Says $clean)
    Check "leaves the file as it was" ((Get-FileHash (Join-Path $h "CLAUDE.md")).Hash -eq $before)
    Write-File (Join-Path $h "CLAUDE.md") @("react-experts and my-backend-developer-team, code-reviewer")
    Deploy $h
    Check "only whole names count" (-not (Says $retired))
    Write-File (Join-Path $h "CLAUDE.md") @("react-expert", ("x" * 1100000))
    Deploy $h
    Check "a file over 1 MB is skipped" (-not (Says $retired))

    $script:case = "the CLAUDE.md where the deploy is started"
    $h = New-Home "retired-project-home"
    $project = Join-Path $work "project"
    Write-File (Join-Path $project "CLAUDE.md") @("ask the solution-architect")
    Push-Location $project
    try { Deploy $h } finally { Pop-Location }
    Check "is checked" (Says "$project\CLAUDE.md names 1 ${retired}: solution-architect.")
    $dev = Join-Path $work "toolkit-checkout"
    Write-File (Join-Path $dev ".claude-plugin\plugin.json") @(Get-Content (Join-Path $work "cache\.claude-plugin\plugin.json"))
    Write-File (Join-Path $dev "docs\CLAUDE.md") @("ask the solution-architect")
    Push-Location (Join-Path $dev "docs")
    try { Deploy $h } finally { Pop-Location }
    Check "but not inside this toolkit's repo" (-not (Says $retired))

    # --- The oldest Claude Code for the model aliases ---
    foreach ($pair in @(@("2.1.353", "older than 2.1.354"), @("2.1.354", "is recent enough"))) {
        $script:case = "Claude Code $($pair[0])"
        $bin = Join-Path $work "bin-$($pair[0])"
        Write-File (Join-Path $bin "claude.cmd") @("@echo $($pair[0]) (Claude Code)")
        $h = New-Home "claude-version"
        With-Env @{ PATH = "$bin;$env:PATH" } { Deploy $h }
        Check "says it $($pair[1])" (Says $pair[1])
    }

    # --- Node, for the release-cycle skill's scope lock ---
    $nodeWarning = "Node 18 or later is not on the PATH"
    $nodeAdvice = "The release-cycle skill's scope lock needs it there before Claude Code starts: install Node, then restart Claude Code. Everything else in the toolkit works without it."
    function Test-WarnsOnce($Found) {
        $text = $script:out -replace '\s', ''
        $want = "$nodeWarning (found: $Found). $nodeAdvice" -replace '\s', ''
        return ([regex]::Matches($text, [regex]::Escape($want)).Count -eq 1)
    }
    $h = New-Home "node-version"

    $script:case = "no node on the PATH"
    $noNode = @($env:PATH -split ';' | Where-Object {
            $folder = $_
            $folder -and -not (@("node.exe", "node.cmd", "node.bat", "node.ps1") | Where-Object { Test-Path -LiteralPath (Join-Path $folder $_) -ErrorAction SilentlyContinue })
        }) -join ';'
    With-Env @{ PATH = $noNode } { Deploy $h }
    Check "exits 0" ($script:code -eq 0)
    if ($reallyElevated) { Skip "this session is elevated, and an elevated run does not look for node" }
    else { Check "warns once" (Test-WarnsOnce "none") }

    foreach ($node in @(
            @{ Case = "Node 16"; Dir = "node16"; Prints = "v16.20.0"; Found = "v16.20.0" },
            @{ Case = "Node 20"; Dir = "node20"; Prints = "v20.11.1"; Found = $null },
            @{ Case = "a node that answers with garbage"; Dir = "nodebad"; Prints = "v20$([char]7)GARBAGE"; Found = "an unreadable version" },
            @{ Case = "a node that exits with an error"; Dir = "nodefail"; Prints = "v20.11.1&exit /b 3"; Found = "an unreadable version" })) {
        $script:case = $node.Case
        $bin = Join-Path $work $node.Dir
        Write-File (Join-Path $bin "node.cmd") @("@echo $($node.Prints)")
        if ($reallyElevated) { Skip "this session is elevated, and an elevated run does not look for node"; continue }
        With-Env @{ PATH = "$bin;$env:PATH" } { Deploy $h }
        Check "exits 0" ($script:code -eq 0)
        if ($node.Found) {
            Check "warns once, saying what it found" (Test-WarnsOnce $node.Found)
        } else {
            Check "does not warn" (-not (Says-Unwrapped $nodeWarning))
            Check "says it is recent enough" (Says-Unwrapped "Node $($node.Prints) is recent enough")
        }
        Check "the raw answer is not printed" (-not (Says "GARBAGE"))
    }

    $bin = Join-Path $work "nodemark"
    $marker = Join-Path $work "node-ran.txt"
    Write-File (Join-Path $bin "node.cmd") @("@echo ran> `"$marker`"", "@echo v16.20.0")
    foreach ($mode in $elevationModes) {
        foreach ($path in @("$bin;$env:PATH", $noNode)) {
            $script:case = "an elevated run ($mode) $(if ($path -eq $noNode) { 'without' } else { 'with' }) node on the PATH"
            Set-Elevation $mode
            With-Env @{ PATH = $path } { Deploy (New-Home "node-$mode-$($path.Length)") }
            Check "exits 0" ($script:code -eq 0)
            Check "node is not started" (-not (Has $marker))
            Check "says so" (Says-Unwrapped "An elevated run does not look for Node")
            Check "does not warn" (-not (Says-Unwrapped $nodeWarning))
        }
    }
    $env:NOE_ASSUME_ELEVATED = $null
    if (-not $reallyElevated) {
        $script:case = "the marker of that node"
        With-Env @{ PATH = "$bin;$env:PATH" } { Deploy $h }
        Check "is left when the run is not elevated" (Has $marker)
    }

    # The official skills come from a small local repository here, never the network.
    $up = Join-Path $work "upstream"
    Write-File (Join-Path $up "skills\pdf\SKILL.md") @("---", "name: pdf", "---", "upstream pdf")
    Write-File (Join-Path $up "skills\docx\SKILL.md") @("---", "name: docx", "---", "upstream docx")
    & git -C $up init -q 2>&1 | Out-Null
    & git -C $up add -A 2>&1 | Out-Null
    & git -C $up -c user.name=test -c user.email=test@example.invalid commit -qm upstream 2>&1 | Out-Null

    $script:case = "official skills on request"
    $h = New-Home "official"
    Write-File (Join-Path $h "skills\pdf\SKILL.md") @("my own pdf skill")
    $env:NOE_OFFICIAL_SKILLS_URL = $up
    Deploy $h @("-WithOfficialSkills")
    Check "exits 0" ($script:code -eq 0)
    Check "a missing one is installed" (Holds (Join-Path $h "skills\docx\SKILL.md") "upstream docx")
    Check "one already there is not overwritten" (Holds (Join-Path $h "skills\pdf\SKILL.md") "my own pdf skill")
    Check "says what it did" (Says "Official Anthropic skills: 1 installed, 1 already present")
    Check "says what upstream lacks" (Says "Official skill 'pptx' not found")

    $script:case = "official skills, upstream unreachable"
    $h = New-Home "official-down"
    $env:NOE_OFFICIAL_SKILLS_URL = (Join-Path $work "no-such-repo")
    Deploy $h @("-WithOfficialSkills")
    Check "the deploy still exits 0" ($script:code -eq 0)
    Check "says nothing was installed" (Says "No official skills were installed")
    Check "installs none" (-not (Has (Join-Path $h "skills\pdf")))
    Remove-Item Env:NOE_OFFICIAL_SKILLS_URL -ErrorAction SilentlyContinue

    # --- Locally edited skills (KI-047) ---

    # The fingerprint as the spec words it, written apart from the deploy's own.
    function Get-BytesPrint([byte[]]$Bytes) {
        $stream = New-Object System.IO.MemoryStream(, $Bytes)
        return (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    function Get-TestPrint($Dir) {
        $root = (Get-Item -LiteralPath $Dir -Force).FullName
        $rels = [string[]]@(Get-ChildItem -LiteralPath $root -Recurse -Force -File | Where-Object { $_.Name -cne '.DS_Store' } |
            ForEach-Object { $_.FullName.Substring($root.Length + 1).Replace('\', '/') })
        [Array]::Sort($rels, [System.StringComparer]::Ordinal)
        $latin1 = [System.Text.Encoding]::GetEncoding(28591)
        $text = ""
        foreach ($rel in $rels) {
            $content = $latin1.GetString([System.IO.File]::ReadAllBytes((Join-Path $root $rel))).Replace("`r", "")
            $text += "$(Get-BytesPrint ($latin1.GetBytes($content)))  $rel`n"
        }
        return (Get-BytesPrint ([System.Text.Encoding]::UTF8.GetBytes($text)))
    }
    # Every entry of an install with the content of each file.
    function Get-State($Root) {
        return (@(Get-ChildItem -LiteralPath $Root -Recurse -Force | Sort-Object FullName | ForEach-Object {
            if ($_.PSIsContainer) { $_.FullName } else { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
        }) -join "`n")
    }
    function Get-Line($File, $Name) {
        if (-not (Test-Path $File)) { return "" }
        return "" + (@(Get-Content -LiteralPath $File | Where-Object { $_.EndsWith(" $Name") }) | Select-Object -First 1)
    }

    # A second source: this repo with one skill and one gate changed, a skill
    # with a dot in its name, and a published list with an older humanizer
    # between lines that must be ignored.
    $ksrc = Join-Path $work "ki-src"
    & git clone -q $Source $ksrc 2>&1 | Out-Null
    $older = Join-Path $work "older"
    Write-File (Join-Path $older "SKILL.md") @("---", "name: humanizer", "---", "an older published version")
    $editedCopy = Join-Path $work "edited-copy"
    Write-File (Join-Path $editedCopy "SKILL.md") @("---", "name: humanizer", "---", "edited by hand")
    $olderPrint = Get-TestPrint $older
    $editedPrint = Get-TestPrint $editedCopy
    Add-Content -LiteralPath (Join-Path $ksrc "skills\quick-fix\SKILL.md") -Value "changed in the second source"
    Add-Content -LiteralPath (Join-Path $ksrc "agents\code-reviewer.md") -Value "changed in the second source"
    Write-File (Join-Path $ksrc "skills\zz.dot-name\SKILL.md") @("---", "name: zz.dot-name", "---")
    Write-File (Join-Path $ksrc "scripts\published-skills.txt") @("# fixture", "not a line", "$editedPrint humanizer and more",
        "$editedPrint  humanizer", "$($editedPrint.ToUpperInvariant()) HUMANIZER", "$($editedPrint.Substring(1)) humanizer", "$olderPrint humanizer")
    & git -C $ksrc add -A 2>&1 | Out-Null
    & git -C $ksrc -c user.name=test -c user.email=test@example.invalid commit -qm second 2>&1 | Out-Null

    # Deploy the second source into one home.
    function Deploy-Second($Target, [string[]]$Extra = @()) {
        $argList = @("-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $DeployScript,
            "-RepoUrl", $ksrc, "-RepoDir", (Join-Path $work "ki-cache"), "-ClaudeDirOverride", $Target) + $Extra
        $raw = (& $shell @argList 2>&1 | Out-String)
        $script:code = $LASTEXITCODE
        $script:raw = $raw
        $script:out = ($raw -replace '\s+', ' ')
    }
    function New-Installed($Name) { $h = New-Home $Name; Deploy $h; return $h }
    function Edit-Skill($Target, $Name) { Add-Content -LiteralPath (Join-Path $Target "skills\$Name\SKILL.md") -Value "edited by hand" }
    function Set-Older($Target) {
        $at = Join-Path $Target "skills\humanizer"
        if (Test-Path $at) { Remove-Item $at -Recurse -Force }
        New-Item -ItemType Directory -Force -Path (Join-Path $Target "skills") | Out-Null
        Copy-Item -Path $older -Destination $at -Recurse -Force
    }
    function Test-SourceSkill($Target, $Name) {
        return ((Get-TestPrint (Join-Path $Target "skills\$Name")) -ceq (Get-TestPrint (Join-Path $ksrc "skills\$Name")))
    }

    $script:case = "an edited skill stops the deploy"
    $h = New-Installed "ki-stop"; Edit-Skill $h "humanizer"
    $state = Get-State $h
    $editedText = Get-TestPrint (Join-Path $h "skills\humanizer")
    Deploy-Second $h
    Check "exits 5" ($script:code -eq 5)
    Check "names the skill" (Says "Locally edited skill 'humanizer'")
    Check "shows how to compare" (Says "git diff --no-index")
    Check "names -KeepLocalSkills" (Says "-KeepLocalSkills")
    Check "names -ReplaceLocalSkills" (Says "-ReplaceLocalSkills")
    Check "says nothing was changed" (Says "Nothing in this install was changed")
    Check "nothing in the install is changed" ((Get-State $h) -ceq $state)
    Deploy-Second $h @("-ForceWipe")
    Check "a forced refresh stops too" ($script:code -eq 5)
    Check "and changes nothing" ((Get-State $h) -ceq $state)
    Deploy-Second $h @("-KeepLocalSkills", "-ReplaceLocalSkills")
    Check "both switches: exits 1" ($script:code -eq 1)
    Check "both switches: nothing is changed" ((Get-State $h) -ceq $state)

    $script:case = "-KeepLocalSkills"
    $lineBefore = Get-Line (Join-Path $h ".noe-skill-prints") "humanizer"
    Deploy-Second $h @("-KeepLocalSkills", "-Strict")
    Check "exits 0" ($script:code -eq 0)
    Check "the edited skill is unchanged" ((Get-TestPrint (Join-Path $h "skills\humanizer")) -ceq $editedText)
    Check "another skill is updated" (Holds (Join-Path $h "skills\quick-fix\SKILL.md") "changed in the second source")
    Check "the agents are updated" (Holds (Join-Path $h "agents\code-reviewer.md") "changed in the second source")
    Check "the summary names the kept skill" (Says "Kept as edited locally: skill 'humanizer'")
    Check "it keeps its line of installed versions" ($lineBefore -and ((Get-Line (Join-Path $h ".noe-skill-prints") "humanizer") -ceq $lineBefore))
    Deploy-Second $h @("-KeepLocalSkills", "-ForceWipe")
    Check "a forced refresh exits 0" ($script:code -eq 0)
    Check "and leaves the kept skill" ((Get-TestPrint (Join-Path $h "skills\humanizer")) -ceq $editedText)

    $script:case = "-ReplaceLocalSkills"
    Deploy-Second $h @("-ReplaceLocalSkills")
    Check "exits 0" ($script:code -eq 0)
    Check "reports it" (Says "Replaced skill 'humanizer', which was edited locally")
    Check "the backup holds the edited copy" (Backup-Holds $h "edited by hand")
    Check "the skill is the source's" (Test-SourceSkill $h "humanizer")
    Edit-Skill $h "humanizer"
    Deploy-Second $h @("-ReplaceLocalSkills", "-ForceWipe")
    Check "with -ForceWipe: exits 0" ($script:code -eq 0)
    Check "with -ForceWipe: reports it" (Says "Replaced skill 'humanizer', which was edited locally")
    Check "with -ForceWipe: redeployed" (Test-SourceSkill $h "humanizer")

    $script:case = "what the deploy records as installed"
    $h = New-Installed "ki-prints"
    $prints = Join-Path $h ".noe-skill-prints"
    $recorded = @(Get-Content -LiteralPath $prints -ErrorAction SilentlyContinue | Where-Object { $_ -cmatch '^[0-9a-f]{64} ' })
    Check "a line for every installed skill" ($recorded.Count -eq @(Get-ChildItem -LiteralPath (Join-Path $h "skills") -Directory -Force).Count)
    $line = Get-Line $prints "release-cycle"
    Check "the line is the fingerprint of the folder" ($line -ceq "$(Get-TestPrint (Join-Path $h 'skills\release-cycle')) release-cycle")
    $listFile = Join-Path $PSScriptRoot "published-skills.txt"
    Check "and the generated list holds it" ($line -and (@(Get-Content -LiteralPath $listFile) -ccontains $line))

    $script:case = "an older published version"
    Set-Older $h
    Deploy-Second $h
    Check "is replaced without a stop" ($script:code -eq 0)
    Check "silently" (-not (Says "Replaced "))
    Check "with the source's" (Test-SourceSkill $h "humanizer")
    $h = New-Home "ki-older-unnamed"; Set-Older $h
    Write-File (Join-Path $h "skills\humanizer\.DS_Store") @("finder")
    Deploy-Second $h
    Check "one no deploy recorded is adopted: exits 0" ($script:code -eq 0)
    Check "and silently" (-not (Says "Replaced "))
    Check "and is now the source's" (Holds (Join-Path $h "skills\humanizer\SKILL.md") "name: humanizer")

    $script:case = "the version the last deploy installed"
    $h = New-Installed "ki-last"
    Write-File (Join-Path $h "skills\humanizer\SKILL.md") @("from an unreleased branch")
    Write-File (Join-Path $h "skills\humanizer\dropped.md") @("a file that version had")
    Write-File (Join-Path $h ".noe-skill-prints") @("$(Get-TestPrint (Join-Path $h 'skills\humanizer')) humanizer")
    Deploy $h
    Check "is replaced without a stop" ($script:code -eq 0)
    Check "no file of it stays" (-not (Has (Join-Path $h "skills\humanizer\dropped.md")))

    $script:case = "garbled lists"
    $h = New-Installed "ki-garbled"
    Copy-Item -LiteralPath (Join-Path $editedCopy "SKILL.md") -Destination (Join-Path $h "skills\humanizer\SKILL.md") -Force
    Write-File (Join-Path $h ".noe-skill-prints") @("rubbish", $editedPrint, "$editedPrint humanizer trailing", "x$editedPrint humanizer")
    Deploy-Second $h
    Check "bad lines are ignored and the edit still stops" ($script:code -eq 5)

    $script:case = "your own skill with our name, never deployed"
    $h = New-Home "ki-own"; Write-File (Join-Path $h "skills\humanizer\SKILL.md") @("my own humanizer")
    $state = Get-State $h
    Deploy $h
    Check "exits 5" ($script:code -eq 5)
    Check "nothing is changed or added" ((Get-State $h) -ceq $state)
    Deploy $h @("-KeepLocalSkills")
    Check "kept: exits 0" ($script:code -eq 0)
    Check "kept: left as it is" (Holds (Join-Path $h "skills\humanizer\SKILL.md") "my own humanizer")
    $claimed = @(Get-Content -LiteralPath (Join-Path $h ".noe-manifest-skills") -ErrorAction SilentlyContinue)
    Check "kept: the manifest does not claim it" ($claimed.Count -gt 0 -and $claimed -cnotcontains "humanizer")

    $script:case = "what counts as an edit"
    $h = New-Installed "ki-edges"; $s = Join-Path $h "skills\release-cycle"
    foreach ($f in @((Join-Path $s "SKILL.md"), (Join-Path $h "skills\humanizer\SKILL.md"))) {
        # Whichever line ending the checkout has, the copy gets the other.
        $text = [System.IO.File]::ReadAllText($f)
        $text = if ($text.Contains("`r")) { $text.Replace("`r", "") } else { $text.Replace("`n", "`r`n") }
        [System.IO.File]::WriteAllText($f, $text, (New-Object System.Text.UTF8Encoding($false)))
    }
    Write-File (Join-Path $s ".DS_Store") @("finder")
    Deploy $h
    Check "line endings and .DS_Store are not" ($script:code -eq 0)
    Write-File (Join-Path $s "added.md") @("mine")
    Deploy $h
    Check "an added file is" ($script:code -eq 5)
    Remove-Item (Join-Path $s "added.md"), (Join-Path $s "SKILL.md") -Force
    Deploy $h
    Check "a deleted file is" ($script:code -eq 5)
    Deploy $h @("-ReplaceLocalSkills")
    $outside = Join-Path $work "ki-outside"
    Write-File (Join-Path $outside "target.md") @("outside")
    New-Junction (Join-Path $s "linked") $outside
    Deploy $h
    Check "a link inside the skill is" ($script:code -eq 5)
    Deploy $h @("-ReplaceLocalSkills")
    Check "replacing it exits 0" ($script:code -eq 0)
    Check "nothing is written through it" (@(Get-ChildItem -LiteralPath $outside -Force).Count -eq 1 -and (Holds (Join-Path $outside "target.md") "outside"))
    Check "and the link is gone" (-not (Has (Join-Path $s "linked")))
    $h = New-Home "ki-dot"; Deploy-Second $h; Edit-Skill $h "zz.dot-name"
    Deploy-Second $h
    Check "a name with a dot and a dash: exits 5" ($script:code -eq 5)
    Check "and is named" (Says "Locally edited skill 'zz.dot-name'")
    Deploy-Second $h @("-KeepLocalSkills")
    Check "and can be kept" (Holds (Join-Path $h "skills\zz.dot-name\SKILL.md") "edited by hand")

    $script:case = "two installs, one with an edited skill"
    $h = New-Installed "ki-two-a"; Edit-Skill $h "humanizer"; $h2 = New-Home "ki-two-b"
    Deploy-Many @($h, $h2)
    Check "exits 5" ($script:code -eq 5)
    Check "the other one is deployed" (Has (Join-Path $h2 "skills\release-cycle\SKILL.md"))
    Check "the edited one is left" (Holds (Join-Path $h "skills\humanizer\SKILL.md") "edited by hand")

} catch {
    # An error that ends the block skips every case after it. Without this the
    # run would end with the checks made so far and exit 0.
    $script:fail++
    Write-Host ("  FAIL  {0}: the suite stopped on an error, the cases after it did not run: {1}" -f $script:case, $_)
} finally {
    Remove-Junctions $work
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host ("{0} passed, {1} failed, {2} skipped" -f $script:pass, $script:fail, $script:skips)
if ($script:fail -gt 0) { exit 1 }
exit 0
