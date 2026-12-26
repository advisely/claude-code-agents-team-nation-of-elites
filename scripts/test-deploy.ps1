<#
.SYNOPSIS
    Tests for deploy_agents.ps1: the manifest-scoped purge, the v5 validation,
    the overlap check, and links in the install. Windows counterpart of
    test-deploy.sh.

.DESCRIPTION
    Every case deploys into a throwaway Claude home under $env:TEMP, so nothing
    outside that directory is read or written. One case needs a home outside
    your own profile and uses a throwaway folder under $env:PUBLIC.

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

$work = Join-Path $env:TEMP ("noe-deploy-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$script:pass = 0
$script:fail = 0
$script:case = ""
$script:out = ""
$script:code = 0

function Check($What, $Ok) {
    if ($Ok) { $script:pass++; Write-Host ("  ok    {0}: {1}" -f $script:case, $What) }
    else     { $script:fail++; Write-Host ("  FAIL  {0}: {1}" -f $script:case, $What) }
}

# Deploy into one home. Extra arguments go to the deploy script.
function Deploy($Target, [string[]]$Extra = @()) {
    $argList = @("-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $DeployScript,
        "-RepoUrl", $Source, "-RepoDir", (Join-Path $work "cache"), "-ClaudeDirOverride", $Target) + $Extra
    $raw = (& powershell.exe @argList 2>&1 | Out-String)
    $script:code = $LASTEXITCODE
    # One line, single spaces: a console may wrap a long message.
    $script:out = ($raw -replace '\s+', ' ')
}
# Deploy into several homes in one run.
function Deploy-Many([string[]]$Targets, [string[]]$Extra = @()) {
    $quote = { param($t) "'" + ($t -replace "'", "''") + "'" }
    $list = ($Targets | ForEach-Object { & $quote $_ }) -join ','
    $command = "& $(& $quote $DeployScript) -RepoUrl $(& $quote $Source) -RepoDir $(& $quote (Join-Path $work 'cache')) -ClaudeDirOverride $list $($Extra -join ' '); exit `$LASTEXITCODE"
    $raw = (& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $command 2>&1 | Out-String)
    $script:code = $LASTEXITCODE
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
    Deploy $h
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
    Check "counts three" (Says "3 overlap(s) to review")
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
    Check "each name is reported once" (Says "3 overlap(s) to review")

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
    Check "is reported in one line" (Says "Plugin old-name@old-mkt shares 9 names with this deploy")
    Check "the line shortens the list" (Says "and 4 more")
    Check "the line names the agent" (Says "agents: code-reviewer")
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
    Check "each is checked on its own" (Says "3 overlap(s) to review")
    Check "the total adds both up" (Says "Overlap check: 4 overlap(s) reported above")
    Deploy-Many @($h, $h2) @("-Strict")
    Check "-Strict exits 3" ($script:code -eq 3)

    $script:case = "an elevated run and a link in an install outside your own profile"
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
            $env:NOE_ASSUME_ELEVATED = '1'
            Deploy $h
            Check "the run exits 4" ($script:code -eq 4)
            Check "says it was skipped" (Says "Skipped:")
            Check "nothing is written through the link" (@(Get-ChildItem $victim -Recurse -Force).Count -eq 1)
            Check "no skills were installed there" (-not (Has (Join-Path $h "skills")))

            $script:case = "an elevated run, the same path written with .. through your own profile"
            $dotted = Join-Path $env:USERPROFILE ("..\..\" + $h.Substring(3))
            Deploy $dotted
            Check "is still skipped" ($script:code -eq 4)
            Check "nothing is written through the link" (@(Get-ChildItem $victim -Recurse -Force).Count -eq 1)

            $script:case = "an elevated run and an install of your own outside your profile"
            $mine = Join-Path $pub "mine"
            Deploy $mine
            Check "exits 0" ($script:code -eq 0)
            Check "is deployed" (Has (Join-Path $mine "agents\code-reviewer.md"))
            Check "is listed as deployed" (Says "Deployed: ")

            $script:case = "a run that is not elevated and a linked skills folder outside your profile"
            $env:NOE_ASSUME_ELEVATED = $null
            $real = Join-Path $pub "real-skills"
            $own2 = Join-Path $pub "own2"
            New-Item -ItemType Directory -Force -Path $real, $own2 | Out-Null
            New-Item -ItemType Junction -Path (Join-Path $own2 "skills") -Value $real | Out-Null
            Deploy $own2
            Check "exits 0" ($script:code -eq 0)
            Check "the skills land behind the link" (Has (Join-Path $real "release-cycle\SKILL.md"))
            (Get-Item -LiteralPath (Join-Path $own2 "skills") -Force).Delete()
        } finally {
            $env:NOE_ASSUME_ELEVATED = $null
            $link = Join-Path $pub "home\agents"
            if (Test-Path $link) { (Get-Item -LiteralPath $link -Force).Delete() }
            Remove-Item $pub -Recurse -Force -ErrorAction SilentlyContinue
        }
    } else {
        Write-Host ("  skip  {0}: no writable folder outside the profile" -f $script:case)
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
        Write-Host ("  skip  {0}: this session may not create file links" -f $script:case)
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
} finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
