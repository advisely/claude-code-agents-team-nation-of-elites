#!/usr/bin/env bash
# Tests for scripts/deploy_agents.sh: the manifest-scoped purge, the v5
# validation, and the overlap check. Every case deploys the committed HEAD of
# this repo into a throwaway Claude home, so nothing outside a temp directory
# is read or written.
#
#   bash scripts/test-deploy.sh
#   DEPLOY_SCRIPT=/path/to/another/deploy_agents.sh bash scripts/test-deploy.sh
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="${DEPLOY_SCRIPT:-$ROOT/scripts/deploy_agents.sh}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/noe-deploy-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

pass=0; fail=0; OUT=""; CODE=0; CASE=""
ok()   { pass=$((pass + 1)); printf '  ok    %s: %s\n' "$CASE" "$1"; }
bad()  { fail=$((fail + 1)); printf '  FAIL  %s: %s\n' "$CASE" "$1"; }
check() { if "${@:2}"; then ok "$1"; else bad "$1"; fi; }

# Deploy into one home. Extra arguments go to the deploy script.
deploy() {
  local home="$1"; shift
  OUT="$(bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$home" "$@" </dev/null 2>&1)"
  CODE=$?
}
code_is()  { [[ "$CODE" -eq "$1" ]]; }
not_code() { [[ "$CODE" -ne "$1" ]]; }
says()     { grep -qF -- "$1" <<<"$OUT"; }
silent()   { ! grep -qF -- "$1" <<<"$OUT"; }
has()      { [[ -e "$1" ]]; }
lacks()    { [[ ! -e "$1" ]]; }
one_entry() { [[ "$(find "$1" -mindepth 1 | wc -l)" -eq 1 ]]; }
newhome()  { local h="$WORK/$1"; mkdir -p "$h"; printf '%s' "$h"; }
write()    { mkdir -p "$(dirname "$1")"; printf '%s\n' "${@:2}" > "$1"; }
# A plugin install with one skill, one command and one agent that collide.
fake_plugin() {  # home, plugin, marketplace
  local dir="$1/plugins/cache/$3/$2/1.0.0"
  write "$dir/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
  write "$dir/commands/quick-fix.md" 'a command'
  write "$dir/agents/reviewer.md" '---' 'name: code-reviewer' '---'
  write "$1/plugins/installed_plugins.json" \
    "{\"version\":2,\"plugins\":{\"$2@$3\":[{\"scope\":\"user\",\"installPath\":\"$dir\",\"version\":\"1.0.0\"}]}}"
}

CLEAN='No overlaps: nothing else on this install shares a name'

CASE='fresh install'
H="$(newhome fresh)"; deploy "$H"
check 'exits 0' code_is 0
check 'both gates installed' has "$H/agents/cyber-sentinel.md"
check 'skills installed' has "$H/skills/release-cycle/SKILL.md"
check 'reports no overlaps' says "$CLEAN"
check 'official skills are not installed by default' lacks "$H/skills/pdf"
check 'says how to get official skills' says '--with-official-skills'

CASE='second deploy of the same home'
deploy "$H" --strict
check 'exits 0, also with --strict' code_is 0
check 'replaces nothing' silent 'Replaced '
check 'reports no overlaps' says "$CLEAN"

CASE='upgrade from a managed v4 install'
H="$(newhome managed)"
write "$H/agents/07_Orchestrators/Chief_Operations_Orchestrator.md" '---' 'name: chief-operations-orchestrator' '---'
write "$H/agents/03_Engineering_Division/Code_Excellence_Guild/Code_Reviewer.md" '---' 'name: code-reviewer' '---'
write "$H/.noe-manifest-agents" '03_Engineering_Division/Code_Excellence_Guild/Code_Reviewer.md' '07_Orchestrators/Chief_Operations_Orchestrator.md'
write "$H/agents/mine.md" '---' 'name: mine' '---'
write "$H/skills/retired-noe-skill/SKILL.md" 'old'
write "$H/skills/my-skill/SKILL.md" '---' 'name: my-skill' '---'
write "$H/.noe-manifest-skills" 'retired-noe-skill'
deploy "$H"
check 'exits 0' code_is 0
check 'retired role files removed' lacks "$H/agents/07_Orchestrators"
check 'old gate file removed' lacks "$H/agents/03_Engineering_Division"
check 'retired skill removed' lacks "$H/skills/retired-noe-skill"
check 'a backup was written first' has "$H/backups"
check 'your own agent is kept' has "$H/agents/mine.md"
check 'your own skill is kept' has "$H/skills/my-skill/SKILL.md"
check 'reports no overlaps' says "$CLEAN"

CASE='forced refresh of that install'
deploy "$H" --force-wipe
check 'exits 0' code_is 0
check 'both gates are back' has "$H/agents/code-reviewer.md"
check 'skills are back' has "$H/skills/release-cycle/SKILL.md"
check 'your own agent is kept' has "$H/agents/mine.md"
check 'your own skill is kept' has "$H/skills/my-skill/SKILL.md"

CASE='a manifest that points outside the install'
H="$(newhome bad-manifest)"
write "$H/keep-me.md" 'not ours'
write "$H/agents/old/Stale.md" '---' 'name: stale' '---'
write "$WORK/elsewhere/victim.md" 'not ours either'
mkdir -p "$H/agents"; ln -s "$WORK/elsewhere" "$H/agents/linked"
write "$H/.noe-manifest-agents" '../keep-me.md' "$H/keep-me.md" 'linked/victim.md' 'old/Stale.md'
write "$H/.noe-manifest-skills" '..' '../agents'
deploy "$H"
check 'exits 0' code_is 0
check 'a path with .. is not followed' has "$H/keep-me.md"
check 'a linked sub-directory is not followed' has "$WORK/elsewhere/victim.md"
check 'the install itself survives' has "$H/agents/code-reviewer.md"
check 'says which entries it ignored' says 'Ignoring manifest entry'
check 'a real stale entry is still removed' lacks "$H/agents/old/Stale.md"
write "$H/.noe-manifest-agents" '../keep-me.md' 'linked/victim.md'
write "$H/.noe-manifest-skills" '..'
deploy "$H" --force-wipe
check 'a forced refresh exits 0' code_is 0
check 'and follows neither' test -e "$H/keep-me.md" -a -e "$WORK/elsewhere/victim.md"

CASE='v4 files with no manifest'
H="$(newhome premanifest)"
write "$H/agents/05_SecOps_and_Infrastructure_Division/Cyber_Sentinel.md" '---' 'name: cyber-sentinel' '---'
deploy "$H"
check 'fails with exit 2' code_is 2
check 'names the duplicate gate' says "More than one file defines 'cyber-sentinel'"
check 'names the leftover directory' says '05_SecOps_and_Infrastructure_Division'
check 'leaves the file it did not install' has "$H/agents/05_SecOps_and_Infrastructure_Division/Cyber_Sentinel.md"

CASE='your own skill with one of our names'
H="$(newhome foreign-skill)"
write "$H/skills/humanizer/SKILL.md" 'my own humanizer'
write "$H/skills/humanizer/notes.md" 'my notes'
deploy "$H"
check 'exits 0' code_is 0
check 'reports the replacement' says "Replaced skill 'humanizer'"
check 'counts it as an overlap' says '1 overlap(s) to review'
check 'your copy is in the backup' grep -rqF 'my own humanizer' "$H/backups"
check 'the live skill is ours' grep -qF 'name: humanizer' "$H/skills/humanizer/SKILL.md"
check 'no stray file is left behind' lacks "$H/skills/humanizer/notes.md"

CASE='an identical skill copied by hand'
H="$(newhome hand-copied)"
mkdir -p "$H/skills"
git -C "$ROOT" archive HEAD skills/release-cycle | tar -x -C "$H"
deploy "$H"
check 'exits 0' code_is 0
check 'adopts it without a warning' silent 'Replaced '
check 'reports no overlaps' says "$CLEAN"

CASE='your own agent file at one of our paths'
H="$(newhome foreign-agent)"
write "$H/agents/code-reviewer.md" '---' 'name: code-reviewer' '---' 'my own reviewer'
deploy "$H"
check 'exits 0' code_is 0
check 'reports the replacement' says 'Replaced agent file code-reviewer.md'
check 'your copy is in the backup' grep -rqF 'my own reviewer' "$H/backups"

CASE='first deploy stopped halfway, then run again'
H="$(newhome aborted)"
write "$H/agents/code-reviewer.md" '---' 'name: code-reviewer' '---' 'my own reviewer'
write "$H/backups" 'a file where the backup directory goes'
deploy "$H"
check 'the first run fails' not_code 0
check 'it leaves your file alone' grep -qF 'my own reviewer' "$H/agents/code-reviewer.md"
check 'it claims nothing' lacks "$H/.noe-manifest-agents"
rm -f "$H/backups"
deploy "$H"
check 'the second run exits 0' code_is 0
check 'it still reports the replacement' says 'Replaced agent file code-reviewer.md'
check 'your copy is in the backup' grep -rqF 'my own reviewer' "$H/backups"

CASE='a directory where an agent file goes'
H="$(newhome agent-dir)"
write "$H/agents/code-reviewer.md/notes.txt" 'my notes'
deploy "$H"
check 'exits 0' code_is 0
check 'reports the replacement' says 'Replaced agent file code-reviewer.md'
check 'your copy is in the backup' grep -rqF 'my notes' "$H/backups"
check 'the gate is a file' test -f "$H/agents/code-reviewer.md"

CASE='a link where a skill goes'
H="$(newhome linked)"
write "$WORK/my-clone/SKILL.md" 'my working copy'
mkdir -p "$H/skills"
ln -s "$WORK/my-clone" "$H/skills/humanizer"
deploy "$H"
check 'exits 0' code_is 0
check 'reports the link' says "Replaced skill 'humanizer', which was a link"
check 'what it pointed to is untouched' grep -qxF 'my working copy' "$WORK/my-clone/SKILL.md"
check 'nothing was added there' one_entry "$WORK/my-clone"
check 'the skill is now a real directory' test ! -L "$H/skills/humanizer"
check 'the live skill is ours' grep -qF 'name: humanizer' "$H/skills/humanizer/SKILL.md"

CASE='another plugin, enabled, with the same names'
H="$(newhome plugin-on)"; fake_plugin "$H" otherplug mkt
write "$H/settings.json" '{' '  "enabledPlugins": {' '    "otherplug@mkt": true' '  }' '}'
deploy "$H"
check 'exits 0 without --strict' code_is 0
check 'names the skill' says "Skill 'humanizer' is also provided by plugin otherplug@mkt"
check 'names the command' says 'Command /quick-fix from plugin otherplug@mkt'
check 'names the agent' says "Agent 'code-reviewer' is also provided by plugin otherplug@mkt"
check 'counts three' says '3 overlap(s) to review'
check 'deletes nothing of the plugin' has "$H/plugins/cache/mkt/otherplug/1.0.0/skills/humanizer/SKILL.md"
deploy "$H" --strict
check '--strict exits 3' code_is 3

CASE='another plugin, not mentioned in settings.json'
H="$(newhome plugin-unset)"; fake_plugin "$H" otherplug mkt
deploy "$H"
check 'still reported' says "Skill 'humanizer' is also provided by plugin otherplug@mkt"
check 'says it is not enabled here' says 'settings.json here does not enable it, so this applies only where a project does.'

CASE='another plugin, installed for one project'
H="$(newhome plugin-project)"; D="$H/plugins/cache/mkt/otherplug/1.0.0"
write "$D/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
write "$H/plugins/installed_plugins.json" \
  "{\"version\":2,\"plugins\":{\"otherplug@mkt\":[{\"scope\":\"project\",\"projectPath\":\"/work/shop\",\"installPath\":\"$D\"}]}}"
deploy "$H"
check 'names the project' says 'it is installed for: /work/shop.'

CASE='another plugin, disabled'
H="$(newhome plugin-off)"; fake_plugin "$H" otherplug mkt
write "$H/settings.json" '{"enabledPlugins":{"otherplug@mkt":false}}'
deploy "$H"
check 'exits 0' code_is 0
check 'is skipped' says "$CLEAN"

CASE='settings.json on one line, another plugin listed first'
H="$(newhome one-line)"; fake_plugin "$H" otherplug mkt
write "$H/settings.json" '{"enabledPlugins":{"first@mkt":true,"otherplug@mkt":false,"last@mkt":true}}'
deploy "$H"
check 'each plugin gets its own value' says "$CLEAN"

CASE='one plugin at two versions, for two scopes'
H="$(newhome two-versions)"; fake_plugin "$H" otherplug mkt
D="$H/plugins/cache/mkt/otherplug"
write "$D/1.1.0/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
write "$H/settings.json" '{"enabledPlugins":{"otherplug@mkt":true}}'
write "$H/plugins/installed_plugins.json" \
  "{\"version\":2,\"plugins\":{\"otherplug@mkt\":[{\"scope\":\"user\",\"installPath\":\"$D/1.0.0\"},{\"scope\":\"project\",\"installPath\":\"$D/1.1.0\"},{\"scope\":\"local\",\"installPath\":\"$D/1.0.0\"}]}}"
deploy "$H"
check 'each name is reported once' says '3 overlap(s) to review'

CASE='a plugin list that cannot be read'
H="$(newhome broken-json)"
write "$H/plugins/installed_plugins.json" '{"version": 2, "plu'
deploy "$H"
check 'says plugins were not checked' says 'installed plugins were NOT checked'
check 'does not claim a clean result' silent "$CLEAN"
deploy "$H" --strict
check '--strict exits 3' code_is 3
write "$H/plugins/installed_plugins.json" '{"plugins":{"p@m":[{"inst'
deploy "$H"
check 'a list cut off after its first key is caught too' says 'installed plugins were NOT checked'

CASE='a home with an accented name'
H="$(newhome "jos$(printf '\303\251')")"; fake_plugin "$H" otherplug mkt
write "$H/settings.json" '{"enabledPlugins":{"otherplug@mkt":true}}'
deploy "$H"
check 'the plugin is still found' says "Skill 'humanizer' is also provided by plugin otherplug@mkt"

CASE='a plugin installed from a local folder'
H="$(newhome local-plugin)"; D="$H/somewhere/my-plugin"
write "$D/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
write "$H/plugins/installed_plugins.json" '{' '  "version": 2,' '  "plugins": {' '    "localplug@dev": [' '      {' \
  "        \"installPath\": \"$D\"" '      }' '    ]' '  }' '}'
deploy "$H"
check 'is named from the plugin list, not its folder' says "provided by plugin localplug@dev (as localplug:humanizer)"

CASE='this repo also installed as a plugin, enabled'
H="$(newhome self-on)"; fake_plugin "$H" noe noe
write "$H/settings.json" '{"enabledPlugins":{"noe@noe":true}}'
deploy "$H"
check 'says everything is listed twice' says 'Plugin noe@noe is enabled AND this script copied the same skills and agents'
check 'counts it once, not per skill' says '1 overlap(s) to review'

CASE='this repo also installed as a plugin, for a project'
H="$(newhome self-project)"; D="$H/plugins/cache/noe/noe/4.3.0"; mkdir -p "$D"
write "$H/plugins/installed_plugins.json" \
  "{\"version\":2,\"plugins\":{\"noe@noe\":[{\"scope\":\"project\",\"projectPath\":\"/work/shop\",\"installPath\":\"$D\"}]}}"
deploy "$H"
check 'warns about the plugin' says 'Plugin noe@noe is installed AND this script copied the same skills and agents'
check 'names the project' says 'it is installed for: /work/shop.'
check 'counts it once' says '1 overlap(s) to review'

CASE='this repo also installed as a plugin, disabled'
H="$(newhome self-off)"; fake_plugin "$H" noe noe
write "$H/settings.json" '{"enabledPlugins":{"noe@noe":false}}'
deploy "$H"
check 'no duplicate' says 'no duplicate listing'
check 'reports no overlaps' says "$CLEAN"

CASE='this repo synced from a Claude account'
H="$(newhome self-synced)"
write "$H/plugins/synced/acct/noe~g2/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
write "$H/plugins/synced/acct/noe~g2/skills/quick-fix/SKILL.md" '---' 'name: quick-fix' '---'
deploy "$H"
check 'one warning, not one per skill' says '1 overlap(s) to review'
check 'says it is the same content' says 'Plugin noe is synced from your Claude account AND this script copied'

CASE='a plugin synced from a Claude account'
H="$(newhome synced)"
write "$H/plugins/synced/acct/sales~g2/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
deploy "$H"
check 'is reported by its plain name' says "provided by plugin sales (synced from your Claude account)"

CASE='your own slash command with a skill name'
H="$(newhome command)"
write "$H/commands/pr-ready.md" 'my command'
deploy "$H"
check 'says /pr-ready is ambiguous' says 'so /pr-ready is ambiguous'
check 'keeps your command' has "$H/commands/pr-ready.md"

CASE='another skill directory declaring one of our names'
H="$(newhome twin-name)"
write "$H/skills/my-humanizer/SKILL.md" '---' 'name: humanizer' '---'
deploy "$H"
check 'is reported' says "declares 'name: humanizer'"
check 'is kept' has "$H/skills/my-humanizer/SKILL.md"

CASE='the same, with the name in quotes'
H="$(newhome twin-quoted)"
write "$H/skills/my-humanizer/SKILL.md" '---' 'name: "humanizer"' '---'
deploy "$H"
check 'is reported' says "declares 'name: humanizer'"

# The official skills come from a small local repository here, never the network.
UP="$WORK/upstream"
write "$UP/skills/pdf/SKILL.md" '---' 'name: pdf' '---' 'upstream pdf'
write "$UP/skills/docx/SKILL.md" '---' 'name: docx' '---' 'upstream docx'
git -C "$UP" init -q
git -C "$UP" add -A
git -C "$UP" -c user.name=test -c user.email=test@example.invalid commit -qm upstream

CASE='official skills on request'
H="$(newhome official)"
write "$H/skills/pdf/SKILL.md" 'my own pdf skill'
NOE_OFFICIAL_SKILLS_URL="$UP" deploy "$H" --with-official-skills
check 'exits 0' code_is 0
check 'a missing one is installed' grep -qF 'upstream docx' "$H/skills/docx/SKILL.md"
check 'one already there is not overwritten' grep -qxF 'my own pdf skill' "$H/skills/pdf/SKILL.md"
check 'says what it did' says 'Official Anthropic skills: 1 installed, 1 already present'
check 'says what upstream lacks' says "Official skill 'pptx' not found"

CASE='official skills, upstream unreachable'
H="$(newhome official-down)"
NOE_OFFICIAL_SKILLS_URL="$WORK/no-such-repo" deploy "$H" --with-official-skills
check 'the deploy still exits 0' code_is 0
check 'says nothing was installed' says 'No official skills were installed'
check 'installs none' lacks "$H/skills/pdf"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[[ "$fail" -eq 0 ]]
