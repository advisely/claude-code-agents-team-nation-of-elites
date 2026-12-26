#!/usr/bin/env bash
# Tests for scripts/deploy_agents.sh: the manifest-scoped purge, the v5
# validation, the overlap check, tools without the GNU options, and the
# hand-off of another account's install (that part runs only as root). Every case deploys the committed HEAD of
# this repo into a throwaway Claude home, so nothing outside a temp directory
# is read or written.
#
#   bash scripts/test-deploy.sh
#   DEPLOY_SCRIPT=/path/to/another/deploy_agents.sh bash scripts/test-deploy.sh
#   NOE_TEST_REPO=/path/to/another/checkout bash scripts/test-deploy.sh
set -uo pipefail

ROOT="${NOE_TEST_REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
SCRIPT="${DEPLOY_SCRIPT:-$ROOT/scripts/deploy_agents.sh}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/noe-deploy-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

pass=0; fail=0; OUT=""; CODE=0; CASE=""
ok()   { pass=$((pass + 1)); printf '  ok    %s: %s\n' "$CASE" "$1"; }
bad()  { fail=$((fail + 1)); printf '  FAIL  %s: %s\n' "$CASE" "$1"; }
check() { if "${@:2}"; then ok "$1"; else bad "$1"; fi; }

# Deploy into one home. Extra arguments go to the deploy script. DEPLOY_CWD is
# the directory to run it from.
DEPLOY_CWD=""
deploy() {
  local home="$1"; shift
  OUT="$(cd "${DEPLOY_CWD:-.}" && bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$home" "$@" </dev/null 2>&1)"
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

CASE='a plugin that is another copy of this toolkit'
H="$(newhome plugin-copy)"; D="$H/plugins/cache/old-mkt/old-name/4.0.0"
for n in $(git -C "$ROOT" ls-tree -d --name-only HEAD skills/ | sed 's|^skills/||' | head -n 8); do
  write "$D/skills/$n/SKILL.md" '---' "name: $n" '---'
done
write "$D/agents/reviewer.md" '---' 'name: code-reviewer' '---'
write "$H/plugins/installed_plugins.json" \
  "{\"version\":2,\"plugins\":{\"old-name@old-mkt\":[{\"scope\":\"user\",\"installPath\":\"$D\"}]}}"
write "$H/settings.json" '{"enabledPlugins":{"old-name@old-mkt":true}}'
deploy "$H"
check 'exits 0' code_is 0
check 'is reported in one line' says 'Plugin old-name@old-mkt shares 9 names with this deploy'
check 'the line shortens the list' says 'and 4 more'
check 'the line names the agent' says 'agents: code-reviewer'
check 'counts it once' says '1 overlap(s) to review'
check 'no line per skill' silent 'is also provided by plugin old-name@old-mkt'

CASE='a project path with a comma in it'
H="$(newhome plugin-comma)"; D="$H/plugins/cache/mkt/otherplug/1.0.0"
write "$D/skills/humanizer/SKILL.md" '---' 'name: humanizer' '---'
write "$H/plugins/installed_plugins.json" \
  "{\"version\":2,\"plugins\":{\"otherplug@mkt\":[{\"scope\":\"project\",\"projectPath\":\"/work/a,b\",\"installPath\":\"$D\"},{\"scope\":\"project\",\"projectPath\":\"/work/c\",\"installPath\":\"$D\"}]}}"
deploy "$H"
check 'the path is shown as it is' says 'it is installed for: /work/a,b; /work/c.'

CASE='a plugin list that only looks whole'
if command -v python3 >/dev/null 2>&1 || command -v node >/dev/null 2>&1; then
  H="$(newhome unbalanced-json)"
  write "$H/plugins/installed_plugins.json" '{"plugins":{"p@m":[{"installPath":"/x"}]}'
  deploy "$H"
  check 'a missing closing brace is caught' says 'installed plugins were NOT checked'
else
  printf '  skip  %s: needs python3 or node\n' "$CASE"
fi

CASE='a json.py planted in the directory the deploy runs from'
if command -v python3 >/dev/null 2>&1; then
  H="$(newhome py-trap)"; fake_plugin "$H" otherplug mkt
  write "$H/settings.json" '{"enabledPlugins":{"otherplug@mkt":true}}'
  write "$WORK/trap-dir/json.py" 'import os' "open(\"$WORK/trap-ran\", \"w\").write(\"ran\")"
  DEPLOY_CWD="$WORK/trap-dir" deploy "$H"
  check 'exits 0' code_is 0
  check 'the planted file is not run' lacks "$WORK/trap-ran"
  check 'the plugin list is still read' says '3 overlap(s) to review'
else
  printf '  skip  %s: needs python3\n' "$CASE"
fi

CASE='manifests written with Windows line endings'
H="$(newhome crlf)"; deploy "$H"
write "$H/agents/old-role.md" '---' 'name: old-role' '---'
write "$H/skills/retired-noe-skill/SKILL.md" 'old'
{ sed 's/$/\r/' "$H/.noe-manifest-agents"; printf 'old-role.md\r\n'; } > "$WORK/crlf-agents"
{ sed 's/$/\r/' "$H/.noe-manifest-skills"; printf 'retired-noe-skill\r\n'; } > "$WORK/crlf-skills"
cp "$WORK/crlf-agents" "$H/.noe-manifest-agents"; cp "$WORK/crlf-skills" "$H/.noe-manifest-skills"
deploy "$H"
check 'exits 0' code_is 0
check 'the retired agent is removed' lacks "$H/agents/old-role.md"
check 'the retired skill is removed' lacks "$H/skills/retired-noe-skill"
check 'current files are not taken for stale ones' silent 'Removed stale managed agent: code-reviewer.md'
check 'no entry is ignored' silent 'Ignoring manifest entry'
check 'nothing is reported as replaced' silent 'Replaced '
check 'the gates are still there' has "$H/agents/code-reviewer.md"

CASE='a skills directory that is itself a link'
H="$(newhome linked-skills-dir)"
write "$WORK/dotfiles/skills/retired-noe-skill/SKILL.md" 'retired content'
write "$WORK/dotfiles/skills/my-skill/SKILL.md" '---' 'name: my-skill' '---'
ln -s "$WORK/dotfiles/skills" "$H/skills"
write "$H/.noe-manifest-skills" 'retired-noe-skill'
deploy "$H"
check 'exits 0' code_is 0
check 'the retired skill is removed' lacks "$WORK/dotfiles/skills/retired-noe-skill"
check 'the backup holds a real copy of it' grep -rqxF 'retired content' "$H/backups"
check 'the backup is not a link' test -z "$(find "$H/backups" -maxdepth 1 -type l)"
check 'your own skill is kept' has "$WORK/dotfiles/skills/my-skill/SKILL.md"
check 'the link is still a link' test -L "$H/skills"

CASE='two installs in one run'
H="$(newhome multi-a)"; H2="$(newhome multi-b)"; fake_plugin "$H2" otherplug mkt
write "$H/commands/pr-ready.md" 'my command'
write "$H2/settings.json" '{"enabledPlugins":{"otherplug@mkt":true}}'
deploy "$H" --claude-dir "$H2"
check 'exits 0' code_is 0
check 'says how many' says 'Deploying to 2 install(s)'
check 'the first is deployed' has "$H/agents/code-reviewer.md"
check 'the second is deployed' has "$H2/skills/release-cycle/SKILL.md"
check 'each is checked on its own' says '3 overlap(s) to review'
check 'the total adds both up' says 'Overlap check: 4 overlap(s) reported above'
deploy "$H" --claude-dir "$H2" --strict
check '--strict exits 3' code_is 3

# Tools that refuse the GNU-only options, as on macOS, and no working getent.
CASE='find and stat without the GNU options'
BSD="$WORK/bsd-bin"; mkdir -p "$BSD"
REAL_FIND="$(command -v find)"; REAL_STAT="$(command -v stat)"
printf '%s\n' '#!/bin/sh' 'for a in "$@"; do' \
  '  if [ "$a" = "-printf" ]; then echo "find: -printf: unknown primary or operator" >&2; exit 1; fi' \
  'done' "exec \"$REAL_FIND\" \"\$@\"" > "$BSD/find"
printf '%s\n' '#!/bin/sh' 'case "$1" in' \
  '  -c) echo "stat: illegal option -- c" >&2; exit 1;;' \
  '  -f) case "$2" in %m) f=%Y;; %Su) f=%U;; %u) f=%u;; *) echo "stat: bad format" >&2; exit 1;; esac' \
  "      shift 2; exec \"$REAL_STAT\" -c \"\$f\" \"\$@\";;" \
  'esac' "exec \"$REAL_STAT\" \"\$@\"" > "$BSD/stat"
printf '%s\n' '#!/bin/sh' 'exit 127' > "$BSD/getent"
chmod +x "$BSD/find" "$BSD/stat" "$BSD/getent"
H="$(newhome bsd-tools)"
PATH="$BSD:$PATH" SUDO_USER="$(id -un)" deploy "$H"
check 'exits 0' code_is 0
check 'both gates installed' has "$H/agents/cyber-sentinel.md"
check 'the agents manifest lists the gate' grep -qxF 'code-reviewer.md' "$H/.noe-manifest-agents"
check 'the skills manifest lists a skill' grep -qxF 'humanizer' "$H/.noe-manifest-skills"
check 'find was not asked for -printf' silent 'unknown primary'
check 'stat was not asked for -c' silent 'illegal option'
check 'reports no overlaps' says "$CLEAN"
write "$H/agents/old-role.md" '---' 'name: old-role' '---'
printf 'old-role.md\n' >> "$H/.noe-manifest-agents"
PATH="$BSD:$PATH" deploy "$H"
check 'a second run still purges what is retired' lacks "$H/agents/old-role.md"
OUT="$(PATH="$BSD:$PATH" bash "$SCRIPT" --list-homes </dev/null 2>&1)"; CODE=$?
check 'listing installs works too' code_is 0
check 'and stat is still not asked for -c' silent 'illegal option'

# Root hands an install that belongs to another account over to that account.
CASE='an install that belongs to another account'
if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  OTHER="$(mktemp -d /tmp/noe-handoff-test.XXXXXX)"; chmod 755 "$OTHER"
  trap 'rm -rf "$WORK" "$OTHER"' EXIT
  H="$OTHER/home/.claude"
  write "$H/commands/pr-ready.md" 'my command'
  chown -R nobody "$OTHER/home"
  # Run from a directory that account cannot enter, with a variable set that
  # makes every bash print who it runs as.
  write "$OTHER/canary.sh" 'echo "CANARY_RAN_AS_$(id -un)"'
  DEPLOY_CWD="$WORK" BASH_ENV="$OTHER/canary.sh" deploy "$H"
  check 'exits 0, started from a directory only root can enter' code_is 0
  check 'the variable is live in the root run' says 'CANARY_RAN_AS_root'
  check "root's environment does not reach the account" silent 'CANARY_RAN_AS_nobody'
  check 'says who it ran as' says 'deployed as nobody'
  check 'the gates are installed' has "$H/agents/code-reviewer.md"
  check 'the files belong to that account' test -n "$(find "$H/skills/release-cycle/SKILL.md" -user nobody)"
  check 'root owns nothing there' test -z "$(find "$OTHER/home" -user root)"
  check 'its overlaps reach the total' says 'Overlap check: 1 overlap(s) reported above'
  deploy "$H" --strict
  check '--strict still exits 3' code_is 3

  # The skills directory is a link to a directory that account cannot write
  # to, and its manifest names a file there as a retired skill.
  CASE='a link planted in an install that belongs to another account'
  write "$OTHER/victim/keep.md" 'root owns this'
  mkdir -p "$OTHER/evil/.claude"
  ln -s "$OTHER/victim" "$OTHER/evil/.claude/skills"
  write "$OTHER/evil/.claude/.noe-manifest-skills" 'keep.md'
  chown -R -h nobody "$OTHER/evil"
  deploy "$OTHER/evil/.claude"
  check 'the deploy fails' not_code 0
  check 'says which account it ran as' says 'run as nobody, stopped with exit code'
  check 'the file behind the link survives' grep -qxF 'root owns this' "$OTHER/victim/keep.md"
  check 'nothing is written through the link' one_entry "$OTHER/victim"
  check 'nothing there changed owner' test -z "$(find "$OTHER/victim" -user nobody)"

  CASE='a proxy setting that holds a password'
  https_proxy='http://user:secretpw@127.0.0.1:9' HTTP_PROXY='other:secretpw@127.0.0.1:9' http_proxy='http://secrettoken@127.0.0.1:9' \
    NOE_OFFICIAL_SKILLS_URL='ssh://git@127.0.0.1/skills' deploy "$OTHER/home/.claude"
  check 'exits 0' code_is 0
  check 'says it was not passed on' says 'https_proxy holds a password or token; not passed'
  check 'also without a scheme' says 'HTTP_PROXY holds a password or token; not passed'
  check 'also a token alone' says 'http_proxy holds a password or token; not passed'
  check 'the token is not shown' silent 'secrettoken'
  check 'a user name alone is passed on' silent 'NOE_OFFICIAL_SKILLS_URL holds'
  check 'the password is not shown' silent 'secretpw'

  CASE='a HOME whose git settings belong to another account'
  mkdir -p "$OTHER/hostile/tpl/hooks"
  write "$OTHER/hostile/tpl/hooks/post-checkout" '#!/bin/sh' "echo ran > '$WORK/hook-ran'"
  chmod +x "$OTHER/hostile/tpl/hooks/post-checkout"
  write "$OTHER/hostile/.gitconfig" '[init]' "  templateDir = $OTHER/hostile/tpl"
  chown -R nobody "$OTHER/hostile"
  H="$(newhome hostile-home)"
  OUT="$(HOME="$OTHER/hostile" bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache-hostile" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 0' code_is 0
  check 'says which home it uses' says "using root's own home"
  check 'the hook of that account is not run' lacks "$WORK/hook-ran"
  check 'the install is deployed' has "$H/agents/code-reviewer.md"

  CASE='a failed install does not stop the next one'
  H2="$(newhome after-failure)"
  deploy "$OTHER/evil/.claude" --claude-dir "$H2"
  check 'the run does not exit 0' not_code 0
  check 'the next install is deployed' has "$H2/agents/code-reviewer.md"
  check 'says that one was not deployed' says 'Not every install was deployed'

  CASE='a relative path that does not exist yet, in a directory of another account'
  mkdir -p "$OTHER/home2"; chown nobody "$OTHER/home2"
  DEPLOY_CWD="$OTHER/home2" deploy '.claude'
  check 'exits 0' code_is 0
  check 'is deployed as that account' says 'deployed as nobody'
  check 'root owns nothing there' test -z "$(find "$OTHER/home2" -user root)"

  CASE='a link of root that leads into the install of another account'
  ln -s "$OTHER/home/.claude" "$WORK/root-link"
  deploy "$WORK/root-link"
  check 'exits 0' code_is 0
  check 'is deployed as that account' says 'deployed as nobody'
  check 'root still owns nothing there' test -z "$(find "$OTHER/home" -user root)"

  CASE='a link of root to a link of another account that leads back to a directory of root'
  mkdir -p "$WORK/roots-own"
  ln -s "$WORK/roots-own" "$OTHER/home2/hop"; chown -h nobody "$OTHER/home2/hop"
  ln -s "$OTHER/home2/hop" "$WORK/chain-link"
  deploy "$WORK/chain-link"
  check 'root does not deploy there itself' not_code 0
  check 'is handed to that account' says 'deployed as nobody'
  check 'nothing is written in the directory of root' lacks "$WORK/roots-own/agents"

  CASE='an install of root with a skills link into the files of another account'
  H="$(newhome root-linked-skills)"
  mkdir -p "$OTHER/home2/their-skills"; chown nobody "$OTHER/home2/their-skills"
  ln -s "$OTHER/home2/their-skills" "$H/skills"
  deploy "$H"
  check 'exits 4' code_is 4
  check 'says which place' says "$H/skills is a link to, or holds, files that are not root's alone"
  check 'says nothing was deployed' says 'Nothing Was Deployed'
  check 'nothing is written through the link' test -z "$(ls -A "$OTHER/home2/their-skills")"
  check 'no agents are installed' lacks "$H/agents/code-reviewer.md"

  CASE='an install below a directory any account can write to'
  mkdir -p "$OTHER/open"; chmod 777 "$OTHER/open"
  deploy "$OTHER/open/.claude"
  check 'exits 4' code_is 4
  check 'says why' says 'accounts other than root can write to'
  check 'nothing is deployed there' lacks "$OTHER/open/.claude"

  CASE='an install below a directory a group other than root can write to'
  mkdir -p "$OTHER/shared"; chgrp "$(id -g nobody)" "$OTHER/shared"; chmod 775 "$OTHER/shared"
  deploy "$OTHER/shared/.claude"
  check 'exits 4' code_is 4
  check 'nothing is deployed there' lacks "$OTHER/shared/.claude"

  CASE='the hand-over flag used by root itself'
  H="$(newhome staged-as-root)"
  OUT="$(bash "$SCRIPT" --staged-source "$ROOT" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 1' code_is 1
  check 'nothing is deployed' lacks "$H/agents"

  CASE='a temporary directory another account controls'
  H="$(newhome foreign-tmp)"
  OUT="$(TMPDIR="$OTHER/home2/tmp-not-there" bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$OTHER/home2/cache" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 0, using /tmp instead' code_is 0
  check 'the install is deployed' has "$H/agents/code-reviewer.md"

  CASE='a repo cache another account can reach'
  mkdir -p "$OTHER/cache-home"; chown nobody "$OTHER/cache-home"
  H="$(newhome private-cache)"
  OUT="$(bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$OTHER/cache-home/cache" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 0' code_is 0
  check 'says it clones privately' says 'using a private temporary clone'
  check 'root runs no git there' lacks "$OTHER/cache-home/cache"
  check 'the install is deployed' has "$H/agents/code-reviewer.md"

  CASE='an install owned by a uid with no account'
  if command -v setpriv >/dev/null 2>&1 && ! id 54321 >/dev/null 2>&1; then
    mkdir -p "$OTHER/nouser/.claude"; chown -R 54321:54321 "$OTHER/nouser"
    deploy "$OTHER/nouser/.claude"
    check 'exits 0' code_is 0
    check 'is deployed as that uid' says 'deployed as uid 54321'
    check 'the files belong to that uid' test -n "$(find "$OTHER/nouser/.claude/agents/code-reviewer.md" -uid 54321)"
  else
    printf '  skip  %s: needs setpriv and a free uid 54321\n' "$CASE"
  fi
else
  printf '  skip  %s: needs root, runuser or sudo, and the nobody account\n' "$CASE"
fi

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
