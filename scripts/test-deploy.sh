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
# What sudo or a shell may carry in would change what a case does.
unset SUDO_USER CLAUDE_CONFIG_DIR XDG_CONFIG_HOME
# Root's work directory goes where no other account controls the way to it
# (sudo may keep the caller's TMPDIR). Paths are physical ones (macOS links
# /tmp and /var).
WORK_BASE="${TMPDIR:-/tmp}"
if [[ "$(id -u)" -eq 0 ]]; then WORK_BASE=/tmp; export TMPDIR=/tmp; fi
WORK="$(cd "$(mktemp -d "$WORK_BASE/noe-deploy-test.XXXXXX")" && pwd -P)"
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
deploy "$H" --replace-local-skills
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
check 'counts the skill and the command' says '2 overlap(s) to review'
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
check 'each name is reported once' says '2 overlap(s) to review'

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
check 'is reported in one line' says 'Plugin old-name@old-mkt shares 8 names with this deploy'
check 'the line shortens the list' says 'and 4 more'
check 'a note names the agent' says 'also provides agent(s) code-reviewer'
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
  check 'the plugin list is still read' says '2 overlap(s) to review'
else
  printf '  skip  %s: needs python3\n' "$CASE"
fi

CASE='manifests written with Windows line endings'
H="$(newhome crlf)"; deploy "$H"
write "$H/agents/old-role.md" '---' 'name: old-role' '---'
write "$H/skills/retired-noe-skill/SKILL.md" 'old'
{ awk '{ printf "%s\r\n", $0 }' "$H/.noe-manifest-agents"; printf 'old-role.md\r\n'; } > "$WORK/crlf-agents"
{ awk '{ printf "%s\r\n", $0 }' "$H/.noe-manifest-skills"; printf 'retired-noe-skill\r\n'; } > "$WORK/crlf-skills"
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
check 'each is checked on its own' says '2 overlap(s) to review'
check 'the total adds both up' says 'Overlap check: 3 overlap(s) reported above'
deploy "$H" --claude-dir "$H2" --strict
check '--strict exits 3' code_is 3

# Tools that refuse the GNU-only options, as on macOS, and no working getent.
if stat -c %Y / >/dev/null 2>&1; then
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
else
  printf '  skip  find and stat without the GNU options: these tools already are the other kind\n'
fi

# Root hands an install that belongs to another account over to that account.
CASE='an install that belongs to another account'
if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  OTHER="$(cd "$(mktemp -d /tmp/noe-handoff-test.XXXXXX)" && pwd -P)"; chmod 755 "$OTHER"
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
  mkdir -p "$OTHER/shared"; chgrp "$(id -gn nobody)" "$OTHER/shared"; chmod 775 "$OTHER/shared"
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

  CASE='a repo cache behind a link another account can re-point'
  mkdir -p "$OTHER/link-home" "$WORK/roots-cache"; chown nobody "$OTHER/link-home"
  ln -s "$WORK/roots-cache" "$OTHER/link-home/ld"
  H="$(newhome linked-cache)"
  OUT="$(bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$OTHER/link-home/ld/cache" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 0' code_is 0
  check 'says it clones privately' says 'using a private temporary clone'
  check 'root runs no git behind the link' lacks "$WORK/roots-cache/cache"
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

# ── Known issues closed in v5.2.0 ────────────────────────────────────────────

# A deploy that must not hang the tests.
BOUND=""
if timeout -k 1 5 true >/dev/null 2>&1; then BOUND="timeout -k 5 90"; fi
bounded() {  # home, more arguments
  local home="$1"; shift
  OUT="$($BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$home" "$@" </dev/null 2>&1)"
  CODE=$?
}

CASE='answering y to the first plugin'
if script -qec true /dev/null </dev/null >/dev/null 2>&1; then
  H="$(newhome plugin-prompt)"; write "$H/commands/pr-ready.md" 'my command'
  write "$WORK/claude-bin/claude" '#!/bin/sh' 'echo "9.9.9 (Claude Code)"'
  chmod +x "$WORK/claude-bin/claude"
  write "$WORK/interactive.sh" "exec bash '$SCRIPT' --repo-url '$ROOT' --repo-dir '$WORK/cache' --claude-dir '$H' --strict"
  OUT="$({ printf 'y\ny\n'; printf 'n\n%.0s' 1 2 3 4 5 6 7 8 9 10 11; sleep 8; } \
    | PATH="$WORK/claude-bin:$PATH" $BOUND script -qec "bash '$WORK/interactive.sh'" /dev/null 2>&1)"; CODE=$?
  check 'the run goes on to the count' says '1 plugin(s) selected'
  check 'the summary is printed' says 'Installation Complete'
  check '--strict is still reached' code_is 3
else
  printf '  skip  %s: needs util-linux script\n' "$CASE"
fi

CASE='a named pipe planted as a manifest'
if [[ -n "$BOUND" ]] && mkfifo "$WORK/fifo-probe" 2>/dev/null; then
  H="$(newhome fifo)"; mkfifo "$H/.noe-manifest-agents" "$H/.noe-manifest-skills"
  bounded "$H"
  check 'the deploy ends' code_is 0
  check 'the agents manifest is a file again' test -f "$H/.noe-manifest-agents"
  check 'the skills manifest is a file again' test -f "$H/.noe-manifest-skills"
else
  printf '  skip  %s: needs timeout and mkfifo\n' "$CASE"
fi

CASE='an agent another plugin also has'
H="$(newhome plugin-agent)"; D="$H/plugins/cache/mkt/snoek/1.0.0"
write "$D/agents/reviewer.md" '---' 'name: code-reviewer' '---'
write "$H/plugins/installed_plugins.json" "{\"plugins\":{\"snoek@mkt\":[{\"installPath\":\"$D\"}]}}"
write "$H/settings.json" '{"enabledPlugins":{"snoek@mkt":true}}'
deploy "$H" --strict
check '--strict exits 0' code_is 0
check 'is a note that names the plugin' says 'also provided by plugin snoek@mkt (as snoek:code-reviewer)'
check 'is not counted' says "$CLEAN"

CASE='the same agent from this toolkit under another name'
H="$(newhome plugin-agent-own)"; D="$H/plugins/cache/mkt/nation-of-elites/1.0.0"
write "$D/agents/reviewer.md" '---' 'name: code-reviewer' '---'
write "$H/plugins/installed_plugins.json" "{\"plugins\":{\"nation-of-elites@mkt\":[{\"installPath\":\"$D\"}]}}"
deploy "$H" --strict
check '--strict exits 3' code_is 3
check 'is counted' says '1 overlap(s) to review'

# The list of retired agents has to be in the clone that is deployed.
DEV="$WORK/dev-repo"
git clone -q "$ROOT" "$DEV"
mkdir -p "$DEV/scripts"
cp "$(dirname "$0")/retired-agents.txt" "$DEV/scripts/retired-agents.txt" 2>/dev/null || true
git -C "$DEV" add -A
git -C "$DEV" -c user.name=test -c user.email=test@example.invalid commit -qm dev --allow-empty
dev_deploy() {  # home
  OUT="$(cd "${DEPLOY_CWD:-.}" && $BOUND bash "$SCRIPT" --repo-url "$DEV" --repo-dir "$WORK/cache-dev" --claude-dir "$1" "${@:2}" </dev/null 2>&1)"
  CODE=$?
}
RETIRED='retired v4 agent name(s)'

CASE='a CLAUDE.md that names retired agents'
H="$(newhome retired)"
write "$H/CLAUDE.md" 'Use Backend_Developer, react-expert and `qa-engineer`.' \
  'Then data-scientist, ml-engineer, ios-developer. Gates: code-reviewer, cyber-sentinel.'
cp "$H/CLAUDE.md" "$WORK/retired-before"
dev_deploy "$H" --strict
check 'is a warning only, also with --strict' code_is 0
check 'names the file, five names and the rest' says "$H/CLAUDE.md names 6 $RETIRED: Backend_Developer, react-expert, qa-engineer, data-scientist, ml-engineer and 1 more."
check 'points to the guide' says 'see MIGRATION_GUIDE.md'
check 'is not an overlap' says "$CLEAN"
check 'leaves the file as it was' cmp -s "$H/CLAUDE.md" "$WORK/retired-before"
write "$H/CLAUDE.md" 'react-experts and my-backend-developer-team, code-reviewer'
dev_deploy "$H"
check 'only whole names count' silent "$RETIRED"
write "$H/CLAUDE.md" 'react-expert'
head -c 1100000 /dev/zero >> "$H/CLAUDE.md"
dev_deploy "$H"
check 'a file over 1 MB is skipped' silent "$RETIRED"
if [[ -n "$BOUND" ]]; then
  rm -f "$H/CLAUDE.md"; mkfifo "$H/CLAUDE.md" 2>/dev/null
  dev_deploy "$H"
  check 'a named pipe is skipped' code_is 0
else
  printf '  skip  %s, named pipe: needs timeout\n' "$CASE"
fi

CASE='the CLAUDE.md where the deploy is started'
H="$(newhome retired-project-home)"
write "$WORK/project/CLAUDE.md" 'ask the solution-architect'
DEPLOY_CWD="$WORK/project" dev_deploy "$H"
check 'is checked' says "$WORK/project/CLAUDE.md names 1 $RETIRED: solution-architect."
write "$DEV/CLAUDE.md" 'ask the solution-architect'
DEPLOY_CWD="$DEV/docs" dev_deploy "$H"
check "this toolkit's own repo is not" silent "$RETIRED"

# Homes of a made-up machine. The test seam keeps the real ones out.
CASE='--all-homes discovery'
SYS="$WORK/sys"
write "$SYS/root/.claude/settings.json" '{}'
mkdir -p "$SYS/home/alice/.claude/projects" "$SYS/home/bob/.claude"
write "$SYS/Users/carol/.claude/history.jsonl" ''
all_homes() {
  OUT="$(unset CLAUDE_CONFIG_DIR SUDO_USER; HOME="$SYS/root" NOE_TEST=1 NOE_TEST_SYSTEM_ROOT="$SYS" \
    $BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" "$@" </dev/null 2>&1)"; CODE=$?
}
all_homes --list-homes
# Nothing is deployed unless every install listed is inside the made-up root.
if grep -q '^  /' <<<"$OUT" && ! grep '^  /' <<<"$OUT" | grep -qvF "  $SYS/"; then
  ok 'lists the made-up installs only'
  all_homes --all-homes
  check 'exits 0' code_is 0
  check 'finds three' says 'Deploying to 3 install(s)'
  check "root's is deployed" has "$SYS/root/.claude/agents/code-reviewer.md"
  check 'one under home is deployed' has "$SYS/home/alice/.claude/agents/code-reviewer.md"
  check 'one under Users is deployed' has "$SYS/Users/carol/.claude/agents/code-reviewer.md"
  check 'one never used is left out' lacks "$SYS/home/bob/.claude/agents"
else
  bad 'lists the made-up installs only'
fi

CASE='the target under sudo'
SYS="$WORK/sudo-sys"; mkdir -p "$SYS/home/alice" "$SYS/home/me"
write "$WORK/getent-bin/getent" '#!/bin/sh' \
  "[ \"\$2\" = noe-alice ] && { echo 'noe-alice:x:4242:4242::$SYS/home/alice:/bin/sh'; exit 0; }" 'exit 2'
chmod +x "$WORK/getent-bin/getent"
sudo_deploy() {
  OUT="$(HOME="$SYS/home/me" SUDO_USER=noe-alice PATH="$WORK/getent-bin:$PATH" \
    $BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" </dev/null 2>&1)"; CODE=$?
}
CLAUDE_CONFIG_DIR='' sudo_deploy
check 'exits 0' code_is 0
check "is the invoking user's install" has "$SYS/home/alice/.claude/agents/code-reviewer.md"
check 'is not the one in HOME' lacks "$SYS/home/me/.claude"
check 'says so' says 'Running under sudo'
CLAUDE_CONFIG_DIR="$SYS/chosen" sudo_deploy
check 'CLAUDE_CONFIG_DIR still wins' has "$SYS/chosen/agents/code-reviewer.md"

# Hand-off cases. Stand-ins on PATH let a case watch, or act, at a fixed point:
# runuser runs as root after the checks and before the switch, rsync runs as
# the account inside the handed-over deploy.
if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  O="$(cd "$(mktemp -d /tmp/noe-handoff-test2.XXXXXX)" && pwd -P)"; chmod 755 "$O"
  trap 'rm -rf "$WORK" "${OTHER:-}" "$O"' EXIT
  mkdir -p "$O/drop"; chmod 777 "$O/drop"
  # The command the script switches accounts with, to stand in front of it.
  RUNNER=runuser; command -v runuser >/dev/null 2>&1 || RUNNER=sudo
  if [[ "$RUNNER" == runuser ]]; then RUNNER_AS=(runuser -u nobody --); else RUNNER_AS=(sudo -n -u nobody); fi
  REAL_RUNNER="$(command -v "$RUNNER")"; REAL_RSYNC="$(command -v rsync)"; REAL_LS="$(command -v ls)"
  NGROUP="$(id -g nobody)"
  shim() {  # directory, name, script lines
    write "$1/$2" '#!/bin/sh' "${@:3}"; chmod 755 "$1" "$1/$2"
  }
  account_home() {  # name → an install that belongs to nobody
    mkdir -p "$O/$1/.claude"; chown -R nobody "$O/$1"; printf '%s' "$O/$1/.claude"
  }

  if [[ -d /proc/$$/fd ]]; then
  CASE='descriptors open in the root shell'
  shim "$O/fdbin" "$RUNNER" "ls -l /proc/\$\$/fd > '$WORK/fds'" "exec $REAL_RUNNER \"\$@\""
  H="$(account_home fds)"
  PATH="$O/fdbin:$PATH" deploy "$H" 7>"$WORK/canary-7" 23>"$WORK/canary-23"
  check 'exits 0' code_is 0
  check 'the switch was watched' test -s "$WORK/fds"
  check 'none above 2 reaches the handed-over run' test -z "$(grep canary- "$WORK/fds")"
  else
    printf '  skip  descriptors open in the root shell: needs /proc to list them\n'
  fi

  CASE='the staged copy'
  shim "$O/stbin" "$RUNNER" 'prev=""; src=""' \
    'for a in "$@"; do [ "$prev" = --staged-source ] && src="$a"; prev="$a"; done' \
    'stage="${src%/src}"; run="$stage/run"' \
    "ls -ld \"\$run\" > '$WORK/st-run' 2>/dev/null; ls -l \"\$run/deploy_agents.sh\" > '$WORK/st-script' 2>/dev/null" \
    "$REAL_RUNNER ${RUNNER_AS[*]:1} sh -c 'if ! cat \"\$1\" >/dev/null; then echo cannot-read; elif chmod o+w \"\$1\" 2>/dev/null; then echo chmod-worked; elif ( true >> \"\$1\" ) 2>/dev/null; then echo append-worked; else echo fixed; fi' sh \"\$run/deploy_agents.sh\" > '$WORK/st-own' 2>&1" \
    "ls -ld \"\$stage\" > '$WORK/st-stage'; ls -ld \"\$src\" > '$WORK/st-src'; ls -ld \"\$stage/log\" > '$WORK/st-log' 2>/dev/null" \
    "if setpriv --reuid 54321 --regid $NGROUP --clear-groups cat \"\$src/agents/code-reviewer.md\" >/dev/null 2>&1; then echo read > '$WORK/st-peer'; else echo refused > '$WORK/st-peer'; fi" \
    "exec $REAL_RUNNER \"\$@\""
  H="$(account_home staged)"
  PATH="$O/stbin:$PATH" deploy "$H"
  check 'exits 0' code_is 0
  check 'the stage is root'\''s and cannot be listed' grep -q '^drwx--x--x.* root ' "$WORK/st-stage"
  check 'the source is the account'\''s alone' grep -q '^dr-x------.* nobody ' "$WORK/st-src"
  check 'the log is root'\''s alone' grep -q '^-rw-------.* root ' "$WORK/st-log"
  if command -v setpriv >/dev/null 2>&1; then
    check 'another member of its group cannot read the source' grep -qx refused "$WORK/st-peer"
  else
    printf '  skip  the staged copy, another member of the group: needs setpriv\n'
  fi
  check 'the script is in a directory of root'\''s' grep -q '^drwxr-x---.* root ' "$WORK/st-run"
  check 'and is root'\''s file' grep -q '^-rw-r-----.* root ' "$WORK/st-script"
  check 'the account can read it and cannot change it' grep -qx fixed "$WORK/st-own"
  grep -qx fixed "$WORK/st-own" 2>/dev/null || printf '        (the account-side check said: %s)\n' "$(tr '\n' ' ' < "$WORK/st-own" 2>&1)"
  check 'what is installed has the usual modes' test -n "$(find "$H/agents/code-reviewer.md" -perm 640)"
  check 'and the directories too' test -n "$(find "$H/skills/release-cycle" -maxdepth 0 -perm 750)"

  CASE='the order in which the stage is handed over'
  REAL_CHMOD="$(command -v chmod)"; REAL_CHOWN="$(command -v chown)"
  mkdir -p "$O/orderbin"
  write "$O/orderbin/chmod" '#!/bin/sh' "case \"\$*\" in */noe-deploy.*) echo \"chmod \$*\" >> '$WORK/order';; esac" "exec $REAL_CHMOD \"\$@\""
  write "$O/orderbin/chown" '#!/bin/sh' 'for last in "$@"; do :; done' \
    "case \"\$*\" in */noe-deploy.*) echo \"chown \$*\" >> '$WORK/order'; ls -ld \"\${last%/*}\" > '$WORK/order-stage';; esac" "exec $REAL_CHOWN \"\$@\""
  "$REAL_CHMOD" 755 "$O/orderbin" "$O/orderbin/chmod" "$O/orderbin/chown"
  H="$(account_home order)"
  PATH="$O/orderbin:$PATH" deploy "$H"
  check 'exits 0' code_is 0
  check 'the owner changes last, without following links' \
    grep -q '^chown -R -P ' <<<"$(grep -E '/noe-deploy\.[^ /]*/(src|home)' "$WORK/order" | tail -n 1)"
  check 'the stage is closed while root works on it' grep -q '^drwx------' "$WORK/order-stage"

  CASE='processes left behind by a handed-over run'
  # One in the group of the run, one that left it; both hold its output open.
  shim "$O/holdbin" rsync "if [ \"\$(id -u)\" != 0 ] && [ ! -e '$O/drop/held' ]; then" \
    "  sleep 47 & echo \$! > '$O/drop/held'" '  command -v setsid >/dev/null && setsid sleep 47 &' 'fi' \
    "exec $REAL_RSYNC \"\$@\""
  H="$(account_home held)"; t0=$SECONDS
  PATH="$O/holdbin:$PATH" bounded "$H"
  check 'exits 0' code_is 0
  check 'the run does not wait for them' test "$((SECONDS - t0))" -lt 30
  check 'the one in its group is ended' test -s "$O/drop/held" -a -z "$(ps -p "$(cat "$O/drop/held" 2>/dev/null || echo 1)" -o pid= 2>/dev/null)"

  CASE='the time limit, without timeout'
  shim "$O/slowbin" timeout 'exit 127'
  shim "$O/slowbin" rsync "if [ \"\$(id -u)\" != 0 ]; then echo \$\$ > '$O/drop/slow'; exec sleep 53; fi" "exec $REAL_RSYNC \"\$@\""
  H="$(account_home slow)"; H2="$(newhome after-slow)"; t0=$SECONDS
  # The bound of the case is resolved before PATH hides timeout; without
  # timeout the stand-in still ends by itself.
  BOUND_HERE=""
  if [[ -n "$BOUND" ]]; then BOUND_HERE="$(command -v timeout) -k 5 90"; fi
  OUT="$(NOE_TEST=1 NOE_HANDOFF_LIMIT=5 $BOUND_HERE env PATH="$O/slowbin:$PATH" bash "$SCRIPT" \
    --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$H" --claude-dir "$H2" </dev/null 2>&1)"; CODE=$?
  check 'the install is reported as not deployed' code_is 1
  check 'says why' says 'reached the time limit of 5 seconds'
  check 'it does not take much longer' test "$((SECONDS - t0))" -lt 40
  check 'the handed-over processes are ended' test -s "$O/drop/slow" -a -z "$(ps -p "$(cat "$O/drop/slow" 2>/dev/null || echo 1)" -o pid= 2>/dev/null)"
  check 'the next install is deployed' has "$H2/agents/code-reviewer.md"

  CASE='C1 controls in the output of a handed-over run'
  shim "$O/c1bin" rsync 'if [ "$(id -u)" != 0 ]; then printf '\''C1TEST:\302\233A\233B\342\234\205\302\205C\n'\''; fi' "exec $REAL_RSYNC \"\$@\""
  shim "$O/noperl" perl 'exit 127'
  c1_line() { LC_ALL=C grep -a '^C1TEST:' <<<"$OUT" | head -n 1; }
  WANT="C1TEST:AB$(printf '\342\234\205')C"
  H="$(account_home c1)"
  PATH="$O/c1bin:$PATH" deploy "$H"
  check 'are removed and UTF-8 is kept' test "$(c1_line)" = "$WANT"
  if command -v setsid >/dev/null 2>&1 || ! { : </dev/tty; } 2>/dev/null; then
    PATH="$O/noperl:$O/c1bin:$PATH" deploy "$H"
    check 'without perl, nothing outside ASCII gets through' test "$(c1_line)" = 'C1TEST:??A?B?????C'
    [[ "$(c1_line)" == 'C1TEST:??A?B?????C' ]] || { printf '        (exit %s, the line as bytes: %s)\n' "$CODE" "$(c1_line | od -An -c | tr -s ' \n' ' ')"; LC_ALL=C tail -n 8 <<<"$OUT" | LC_ALL=C tr -c '\11\12\40-\176' '?' | sed 's/^/        | /'; }
  else
    printf '  skip  %s, without perl: needs setsid, or no terminal\n' "$CASE"
  fi

  CASE='a directory of root that an ACL opens'
  ACLDIR="$O/acl"; mkdir -p "$ACLDIR"
  shim "$O/aclbin" ls 'for last in "$@"; do :; done' \
    "if [ \"\$last\" = '$ACLDIR' ] && [ \"\$1\" = -ld ]; then $REAL_LS -ld \"\$last\" | awk '{ \$1 = \$1 \"+\"; print }'; exit 0; fi" \
    "if [ \"\$last\" = '$ACLDIR' ] && [ \"\$1\" = -lde ] && [ -f '$WORK/acl-mac' ]; then echo 'drwxr-xr-x+ 2 root wheel 64 $ACLDIR'; cat '$WORK/acl-mac'; exit 0; fi" \
    "exec $REAL_LS \"\$@\""
  cp -R "$O/aclbin" "$O/aclbin-get"; chmod 755 "$O/aclbin-get"
  shim "$O/aclbin-get" getfacl 'for last in "$@"; do :; done' \
    "if [ \"\$last\" = '$ACLDIR' ]; then [ -f '$WORK/acl' ] || exit 1; cat '$WORK/acl'; exit 0; fi" \
    "printf 'user::rwx\\ngroup::r-x\\nother::r-x\\n'"
  acl_deploy() { rm -rf "$ACLDIR/.claude"; PATH="$O/aclbin-get:$PATH" deploy "$ACLDIR/.claude"; }
  write "$WORK/acl" '# file: x' 'user::rwx' 'user:65534:rwx' 'group::r-x' 'mask::rwx' 'other::r-x'
  acl_deploy
  check 'a named user with write: not deployed' code_is 4
  check 'says why' says 'accounts other than root can write to'
  check 'nothing is written there' lacks "$ACLDIR/.claude"
  write "$WORK/acl" 'user::rwx' 'group::r-x' 'group:100:rwx' 'mask::rwx' 'other::r-x'
  acl_deploy
  check 'a named group with write: not deployed' code_is 4
  write "$WORK/acl" 'user::rwx' 'group::r-x' 'mask::r-x' 'other::r-x' 'default:user::rwx' 'default:user:65534:rwx' 'default:mask::rwx'
  acl_deploy
  check 'a default entry with write: not deployed' code_is 4
  write "$WORK/acl" 'user::rwx' 'user:65534:r-x' 'group::r-x' 'mask::r-x' 'other::r-x'
  acl_deploy
  check 'an entry that only reads is fine' code_is 0
  write "$WORK/acl" 'user::rwx' "user:65534:rwx$(printf '\t')#effective:r-x" 'group::r-x' 'mask::r-x' 'other::r-x'
  acl_deploy
  check 'write that the mask takes away is fine' code_is 0
  rm -f "$WORK/acl"
  acl_deploy
  check 'an ACL that cannot be read: not deployed' code_is 4
  if ! command -v getfacl >/dev/null 2>&1; then
    rm -rf "$ACLDIR/.claude"; PATH="$O/aclbin:$PATH" deploy "$ACLDIR/.claude"
    check 'no getfacl to read it with: not deployed' code_is 4
    write "$WORK/acl-mac" ' 0: user:nobody allow add_file,search'
    PATH="$O/aclbin:$PATH" deploy "$ACLDIR/.claude"
    check 'a macOS entry with write: not deployed' code_is 4
    write "$WORK/acl-mac" ' 0: group:everyone deny delete' ' 1: user:nobody allow list,search'
    PATH="$O/aclbin:$PATH" deploy "$ACLDIR/.claude"
    check 'macOS entries that give no write are fine' code_is 0
  fi

  CASE='what root probes through links'
  mkdir -p "$O/secret/projects"
  H="$(account_home probe)"; ln -s "$O/secret/projects" "$H/projects"; chown -h nobody "$H/projects"
  H2="$(account_home probe-own)"; mkdir -p "$O/probe-own/real"; chown nobody "$O/probe-own/real"
  ln -s "$O/probe-own/real" "$H2/projects"; chown -h nobody "$H2/projects"
  OUT="$(CLAUDE_CONFIG_DIR="$H" $BOUND bash "$SCRIPT" --list-homes </dev/null 2>&1)"; CODE=$?
  check 'exits 0' code_is 0
  check "a link of the account to root's files is not followed" silent "$H "
  OUT="$(CLAUDE_CONFIG_DIR="$H2" $BOUND bash "$SCRIPT" --list-homes </dev/null 2>&1)"; CODE=$?
  check "a link to the account's own files still counts" says "$H2 "

  CASE='a skills directory swapped for a link during a hand-over'
  H="$(account_home swap)"; mkdir -p "$H/skills" "$O/victim"; chown nobody "$H/skills"
  write "$O/victim/keep.md" 'root owns this'
  write "$H/.noe-manifest-skills" 'keep.md'; chown nobody "$H/.noe-manifest-skills"
  shim "$O/swapbin" "$RUNNER" "rmdir '$H/skills' && ln -s '$O/victim' '$H/skills' && echo swapped > '$WORK/swapped'" "exec $REAL_RUNNER \"\$@\""
  PATH="$O/swapbin:$PATH" deploy "$H"
  check 'the swap happened after the checks' test -s "$WORK/swapped"
  check 'the deploy fails' not_code 0
  check 'the file behind the link survives' grep -qxF 'root owns this' "$O/victim/keep.md"
  check 'nothing is written through it' one_entry "$O/victim"

  CASE='an install link swapped during a hand-over'
  H="$(account_home swap-target)"; mkdir -p "$O/links" "$O/roots"; chown nobody "$O/links"
  ln -s "$H" "$O/links/claude"; chown -h nobody "$O/links/claude"
  shim "$O/swapbin2" "$RUNNER" "rm '$O/links/claude' && ln -s '$O/roots' '$O/links/claude'" "exec $REAL_RUNNER \"\$@\""
  PATH="$O/swapbin2:$PATH" deploy "$O/links/claude"
  check 'exits 0' code_is 0
  check 'the install that was checked is deployed' has "$H/agents/code-reviewer.md"
  check 'nothing is written where the link leads now' test -z "$(ls -A "$O/roots")"

  CASE='retired names in a hand-over'
  H="$(account_home retired)"
  write "$H/CLAUDE.md" 'ask the devops-engineer'
  dev_deploy "$H"
  check 'the account reads its own file' says "$H/CLAUDE.md names 1 $RETIRED: devops-engineer."
  write "$O/private.md" 'ask the sre-specialist'; chmod 600 "$O/private.md"
  rm "$H/CLAUDE.md"; ln -s "$O/private.md" "$H/CLAUDE.md"; chown -h nobody "$H/CLAUDE.md"
  dev_deploy "$H"
  check "root does not read for it what it cannot" silent "$RETIRED"
  rm "$H/CLAUDE.md"
  write "$O/proj/CLAUDE.md" 'ask the platform-engineer'
  DEPLOY_CWD="$O/proj" SUDO_USER=nobody dev_deploy "$H"
  check 'under sudo the project is checked for the invoking user' says "$O/proj/CLAUDE.md names 1 $RETIRED: platform-engineer."
  DEPLOY_CWD="$O/proj" SUDO_USER='' dev_deploy "$H"
  check 'but not for an account that did not start it' silent "$RETIRED"
  DEPLOY_CWD="$O/proj" SUDO_USER=nobody dev_deploy "$(newhome retired-roots)"
  check "nor for root's install under sudo" silent "$RETIRED"
else
  printf '  skip  hand-off cases of v5.2.0: need root, the nobody account and runuser or sudo\n'
fi

CASE='the oldest Claude Code that is recent enough'
write "$WORK/old-claude/claude" '#!/bin/sh' 'echo "2.1.353 (Claude Code)"'
write "$WORK/new-claude/claude" '#!/bin/sh' 'echo "2.1.354 (Claude Code)"'
chmod +x "$WORK/old-claude/claude" "$WORK/new-claude/claude"
H="$(newhome min-version)"
PATH="$WORK/old-claude:$PATH" deploy "$H"
check '2.1.353 is too old' says 'Claude Code 2.1.353 is older than 2.1.354'
PATH="$WORK/new-claude:$PATH" deploy "$H"
check '2.1.354 is not' says 'Claude Code 2.1.354 is recent enough'

NODE_WARNING='Node 18 or later is not on the PATH'
NODE_ADVICE="The release-cycle skill's scope lock needs it there before Claude Code starts: install Node, then restart Claude Code. Everything else in the toolkit works without it."
warns_once() { [[ "$(grep -cF -- "$NODE_WARNING (found: $1). $NODE_ADVICE" <<<"$OUT")" -eq 1 ]]; }
fake_node() {  # directory, line of the script
  write "$WORK/$1/node" '#!/bin/sh' "$2"; chmod +x "$WORK/$1/node"
}

CASE='no node on the PATH'
# Each PATH folder that holds a node is replaced by links to all else in it.
NONODE=""; n=0
IFS=: read -ra path_parts <<<"$PATH"
for d in "${path_parts[@]}"; do
  if [[ -e "$d/node" ]]; then
    n=$((n + 1)); mkdir -p "$WORK/nonode/$n"
    ln -s "$d"/* "$WORK/nonode/$n/"; rm -f "$WORK/nonode/$n/node"
    d="$WORK/nonode/$n"
  fi
  NONODE="$NONODE${NONODE:+:}$d"
done
H="$(newhome node-version)"
PATH="$NONODE" deploy "$H"
check 'exits 0' code_is 0
check 'warns once' warns_once none

CASE='Node 16'
fake_node node16 'echo v16.20.0'
PATH="$WORK/node16:$PATH" deploy "$H"
check 'exits 0' code_is 0
check 'warns once, with the version' warns_once v16.20.0

CASE='Node 20'
fake_node node20 'echo v20.11.1'
PATH="$WORK/node20:$PATH" deploy "$H"
check 'exits 0' code_is 0
check 'does not warn' silent "$NODE_WARNING"
check 'says it is recent enough' says 'Node v20.11.1 is recent enough'

CASE='a node that answers with garbage'
fake_node nodebad "printf 'v20\\007GARBAGE\\n'"
PATH="$WORK/nodebad:$PATH" deploy "$H"
check 'exits 0' code_is 0
check 'warns once' warns_once 'an unreadable version'
check 'the answer is not printed' silent 'GARBAGE'

CASE='a node that exits with an error'
fake_node nodefail 'echo v20.11.1; exit 3'
PATH="$WORK/nodefail:$PATH" deploy "$H"
check 'exits 0' code_is 0
check 'warns once' warns_once 'an unreadable version'

CASE='a control character in a path'
NL="$(printf 'a\nb')"
DEPLOY_CWD="$WORK" deploy "$WORK/ctrl-$NL"   # a script that splits it writes to a relative b
check 'a target is refused' code_is 1
check 'says so' says 'holds a control character'
check 'nothing is created' lacks "$WORK/ctrl-$NL"
H="$(newhome ctrl-env)"
for v in HOME TMPDIR CLAUDE_CONFIG_DIR; do
  OUT="$(env "$v=$WORK/$NL" bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check "$v is refused" says "Refused: $v holds a control character."
done
OUT="$(bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/$NL" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'the repo cache is refused' says 'Refused: REPO_DIR holds a control character.'

# Paths that only root has to distrust, and what a root run passes on.
if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  R="$(cd "$(mktemp -d /tmp/noe-root-test.XXXXXX)" && pwd -P)"; chmod 755 "$R"
  trap 'rm -rf "$WORK" "${OTHER:-}" "${O:-}" "$R"' EXIT
  mkdir -p "$R/drop" "$R/theirs/.claude"; chmod 777 "$R/drop"; chown -R nobody "$R/theirs"
  run_root() {  # arguments of the deploy script; variables are set by the caller
    OUT="$(bash "$SCRIPT" --repo-url "$ROOT" "$@" </dev/null 2>&1)"; CODE=$?
  }

  CASE='a path below a sticky directory that does not exist yet'
  mkdir -p "$R/sticky"; chmod 1777 "$R/sticky"
  deploy "$R/sticky/x/.claude"
  check 'the target is refused' code_is 4
  check 'says why' says 'accounts other than root can write to'
  check 'nothing is created' lacks "$R/sticky/x"
  H="$(newhome sticky-cache)"
  run_root --repo-dir "$R/sticky/y/cache" --claude-dir "$H"
  check 'a cache there is not used' says 'using a private temporary clone'
  check 'and not created' lacks "$R/sticky/y"
  check 'the deploy still works' code_is 0
  HOME="$R/sticky" run_root --repo-dir "$WORK/cache" --claude-dir "$H"
  check 'a sticky HOME is not used' says "using root's own home"

  CASE='.. after a part that does not exist'
  deploy "$R/none/../theirs/.claude"
  check 'is refused' code_is 4
  check 'says why' says "has a '..' after a part that does not exist"
  check 'the missing part is not created' lacks "$R/none"
  check 'nothing lands in the other account' lacks "$R/theirs/.claude/agents"
  mkdir -p "$R/there"
  deploy "$R/there/../theirs/.claude"
  check '.. after a directory that exists is followed' code_is 0
  check 'and handed to the owner' says 'deployed as nobody'
  ln -s "$R/there" "$R/theirs/hop"; chown -h nobody "$R/theirs/hop"
  deploy "$R/theirs/hop/../new/.claude"
  check ".. behind another account's link is refused" code_is 4
  check 'nothing is created' lacks "$R/new"

  CASE='more than one account on a path'
  mkdir -p "$R/two/mine/.claude"
  chown 54321 "$R/two"; chown -R nobody "$R/two/mine"
  deploy "$R/two/mine/.claude"
  check 'two owners: refused' code_is 4
  check 'nothing is deployed' lacks "$R/two/mine/.claude/agents"
  mkdir -p "$R/open-theirs/mine/.claude"
  chown -R nobody "$R/open-theirs"; chmod 777 "$R/open-theirs"
  deploy "$R/open-theirs/mine/.claude"
  check "another's directory that anyone can write to: refused" code_is 4
  check 'nothing is deployed there' lacks "$R/open-theirs/mine/.claude/agents"

  CASE='a loop of links'
  ln -s "$R/loop-b" "$R/loop-a"; ln -s "$R/loop-a" "$R/loop-b"
  deploy "$R/loop-a/.claude"
  check 'is refused' code_is 4

  CASE='GIT_ variables under sudo'
  H="$(newhome git-env)"
  mkdir -p "$R/theirs/tpl/hooks"
  write "$R/theirs/tpl/hooks/post-checkout" '#!/bin/sh' "echo ran > '$WORK/env-hook-ran'"
  chmod +x "$R/theirs/tpl/hooks/post-checkout"; chown -R nobody "$R/theirs/tpl"
  SUDO_USER=nobody GIT_TEMPLATE_DIR="$R/theirs/tpl" run_root --repo-dir "$WORK/cache-env" --claude-dir "$H"
  check 'exits 0' code_is 0
  check 'says which are dropped' grep -q 'Run through sudo: not using .*GIT_TEMPLATE_DIR' <<<"$OUT"
  check 'the hook is not run' lacks "$WORK/env-hook-ran"

  CASE='PERL variables under sudo, when the hash tool is shasum'
  # shasum is a Perl script: without sha256sum, root must not call it before the
  # PERL variables are dropped. The stand-in notes what each call was given.
  H="$(newhome perl-env)"
  REAL_SHA="$(command -v sha256sum || command -v shasum)"
  write "$R/perlbin/sha256sum" '#!/bin/sh' 'exit 127'
  write "$R/perlbin/shasum" '#!/bin/sh' "echo \"perl5opt=\${PERL5OPT+set}\" >> '$R/drop/perl-env'" \
    "case \"$REAL_SHA\" in *sha256sum) shift 2 ;; esac" "exec '$REAL_SHA' \"\$@\""
  chmod +x "$R/perlbin/sha256sum" "$R/perlbin/shasum"
  SUDO_USER=nobody PERL5OPT=-w PATH="$R/perlbin:$PATH" run_root --repo-dir "$WORK/cache-perl" --claude-dir "$H"
  check 'exits 0' code_is 0
  check 'says it is dropped' grep -q 'Run through sudo: not using .*PERL5OPT' <<<"$OUT"
  check 'shasum is used' grep -qxF 'perl5opt=' "$R/drop/perl-env"
  check 'and never with PERL5OPT' test -z "$(grep -xF 'perl5opt=set' "$R/drop/perl-env")"

  CASE="root's git settings file that is another account's"
  mkdir -p "$R/roothome"
  write "$R/theirs/gitconfig" '[init]' "  templateDir = $R/theirs/tpl"; chown nobody "$R/theirs/gitconfig"
  ln -s "$R/theirs/gitconfig" "$R/roothome/.gitconfig"
  rm -f "$WORK/env-hook-ran"
  HOME="$R/roothome" run_root --repo-dir "$WORK/cache-cfg" --claude-dir "$(newhome git-cfg)"
  check 'exits 0' code_is 0
  check 'warns' says "git runs without root's global settings"
  check 'the hook is not run' lacks "$WORK/env-hook-ran"

  CASE='XDG_CONFIG_HOME of another account'
  mkdir -p "$R/theirs/xdg/git" "$R/plainhome"
  write "$R/theirs/xdg/git/config" '[init]' "  templateDir = $R/theirs/tpl"; chown -R nobody "$R/theirs/xdg"
  rm -f "$WORK/env-hook-ran"
  HOME="$R/plainhome" XDG_CONFIG_HOME="$R/theirs/xdg" run_root --repo-dir "$WORK/cache-xdg" --claude-dir "$(newhome xdg)"
  check 'exits 0' code_is 0
  check 'its settings are not used' lacks "$WORK/env-hook-ran"

  CASE='claude, semgrep and node of another account'
  write "$R/theirs/bin/claude" '#!/bin/sh' "echo ran >> '$R/drop/claude-ran'" 'echo 9.9.9'
  write "$R/theirs/bin/semgrep" '#!/bin/sh' "echo ran >> '$R/drop/semgrep-ran'" 'echo 9.9.9'
  write "$R/theirs/bin/node" '#!/bin/sh' "echo ran >> '$R/drop/node-ran'" 'echo v20.11.1'
  chmod 755 "$R/theirs/bin/claude" "$R/theirs/bin/semgrep" "$R/theirs/bin/node"; chown -R nobody "$R/theirs/bin"
  PATH="$R/theirs/bin:$PATH" deploy "$(newhome tools)"
  check 'exits 0' code_is 0
  check 'claude is not run' lacks "$R/drop/claude-ran"
  check 'semgrep is not run' lacks "$R/drop/semgrep-ran"
  check 'node is not run' lacks "$R/drop/node-ran"
  check 'says so of node' says "Not running node: $R/theirs/bin/node is not root's alone."
  check 'says so' says "Not running claude: $R/theirs/bin/claude is not root's alone."

  # What arrives in the run of the other account: rsync runs there.
  CASE='addresses passed to the run of another account'
  write "$R/bin/rsync" '#!/bin/sh' \
    "if [ \"\$(id -u)\" != 0 ]; then echo \"\${NOE_OFFICIAL_SKILLS_URL-unset}|\${https_proxy-unset}\" > '$R/drop/got'; fi" \
    "exec $(command -v rsync) \"\$@\""
  chmod 755 "$R/bin" "$R/bin/rsync"
  got() { cat "$R/drop/got" 2>/dev/null; }
  pass_on() {  # mirror address, proxy, more arguments
    rm -f "$R/drop/got"
    OUT="$(NOE_OFFICIAL_SKILLS_URL="$1" https_proxy="$2" PATH="$R/bin:$PATH" \
      bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$R/theirs/.claude" "${@:3}" </dev/null 2>&1)"; CODE=$?
  }
  pass_on 'ssh://git@127.0.0.1/skills' 'http://127.0.0.1:9'
  check 'a user name in an ssh address arrives' test "$(got)" = 'ssh://git@127.0.0.1/skills|http://127.0.0.1:9'
  pass_on 'git@127.0.0.1:skills' 'http://127.0.0.1:9'
  check 'and in an scp-like one' test "$(got)" = 'git@127.0.0.1:skills|http://127.0.0.1:9'
  for bad_url in 'https://127.0.0.1/s?private_token=qsecret' 'https://127.0.0.1/s#qsecret' 'https:/u:qsecret@127.0.0.1/s' 'https:///u:qsecret@127.0.0.1/s'; do
    pass_on "$bad_url" 'http://127.0.0.1:9'
    check "the mirror $bad_url is held back" test "$(got)" = 'unset|http://127.0.0.1:9'
  done
  for bad_url in 'http:/u:psecret@127.0.0.1:9' 'http:///u:psecret@127.0.0.1:9' 'http://127.0.0.1:9/?t=psecret' 'http://127.0.0.1:9/#psecret' 'http://127.0.0.1:9/a@psecret'; do
    pass_on 'git@127.0.0.1:skills' "$bad_url"
    check "the proxy $bad_url is held back" test "$(got)" = 'git@127.0.0.1:skills|unset'
  done
  pass_on 'https://127.0.0.1:9/s?private_token=qsecret' 'http://127.0.0.1:9' --with-official-skills
  check 'exits 0' code_is 0
  check 'says official skills were left out' says 'Official skills were not installed for nobody.'
  check 'and fetches none from elsewhere' lacks "$R/theirs/.claude/skills/pdf"
  check 'that run is not asked for them' silent "Installing Anthropic's official skills"
  check 'the secret is not shown' silent 'qsecret'
else
  printf '  skip  root path and hand-over cases: need root, the nobody account and runuser or sudo\n'
fi

# ── Gaps the reviews of v5.2.0 found ─────────────────────────────────────────

CASE='a plugin whose name only contains ours'
H="$(newhome plugin-near)"; D="$H/plugins/cache/mkt/noe-tools/1.0.0"
write "$D/agents/reviewer.md" '---' 'name: code-reviewer' '---'
write "$H/plugins/installed_plugins.json" "{\"plugins\":{\"noe-tools@mkt\":[{\"installPath\":\"$D\"}]}}"
write "$H/settings.json" '{"enabledPlugins":{"noe-tools@mkt":true}}'
deploy "$H" --strict
check 'is not taken for this toolkit' code_is 0

CASE='retired names the user has agents of their own for'
H="$(newhome own-agents)"
write "$H/agents/react-expert.md" '---' 'name: react-expert' '---'
write "$H/CLAUDE.md" 'ask react-expert, then @agent-qa-engineer'
dev_deploy "$H"
check 'their own is not reported, @agent- is' says "$H/CLAUDE.md names 1 $RETIRED: qa-engineer."
write "$WORK/own-project/.claude/agents/Backend_Developer.md" '---' 'name: backend-developer' '---'
write "$WORK/own-project/CLAUDE.md" 'ask backend-developer'
DEPLOY_CWD="$WORK/own-project" dev_deploy "$(newhome own-agents-2)"
check "nor one of the project's" silent "$RETIRED"

CASE='a large manifest where the deploy is started'
write "$WORK/big-manifest/.claude-plugin/plugin.json" '{ "name": "noe",' '  "x": "' "$(head -c 70000 /dev/zero | tr '\0' x)" '" }'
write "$WORK/big-manifest/CLAUDE.md" 'ask the solution-architect'
DEPLOY_CWD="$WORK/big-manifest" dev_deploy "$(newhome big-manifest-home)"
check 'is not read' says "$WORK/big-manifest/CLAUDE.md names 1 $RETIRED"

CASE='a cache that was cloned from another address'
H="$(newhome other-source)"; mkdir -p "$WORK/home-two"; CACHE2="$WORK/home-two/.cache/nation-of-elites"
OUT="$(HOME="$WORK/home-two" $BOUND bash "$SCRIPT" --repo-url "$ROOT" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'the first deploy exits 0' code_is 0
write "$DEV/skills/zz-other-source/SKILL.md" '---' 'name: zz-other-source' 'description: marks the second source' '---'
git -C "$DEV" add skills/zz-other-source
git -C "$DEV" -c user.name=test -c user.email=test@example.invalid commit -qm 'a source with one more skill'
OUT="$(HOME="$WORK/home-two" $BOUND bash "$SCRIPT" --repo-url "$DEV" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'the second deploy exits 0' code_is 0
check 'says the cache is replaced' says 'was cloned from another address — replacing it'
check 'the cache now comes from the address that was given' test "$(git -C "$CACHE2" config --get remote.origin.url)" = "$DEV"
check 'what is installed comes from there' has "$H/skills/zz-other-source/SKILL.md"
# A folder the caller names may be a checkout of theirs: it is never deleted,
# and what is deployed is still what --repo-url names.
touch "$CACHE2/not-committed-work"
H="$(newhome other-source-given)"
OUT="$($BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$CACHE2" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'a --repo-dir from another address: exits 0' code_is 0
check 'a --repo-dir from another address: says it is left as it is' says 'was cloned from another address than --repo-url. It is yours and is left as it is'
check 'a --repo-dir from another address: nothing in it is lost' has "$CACHE2/not-committed-work"
check 'a --repo-dir from another address: it still comes from its own address' test "$(git -C "$CACHE2" config --get remote.origin.url)" = "$DEV"
check 'a --repo-dir from another address: what is installed is what --repo-url names' lacks "$H/skills/zz-other-source"
check 'a --repo-dir from another address: the gates are installed' has "$H/agents/cyber-sentinel.md"
# The same when it cannot be updated: it used to be deleted and cloned again.
git -C "$CACHE2" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m 'a local commit'
git -C "$DEV" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m 'and one upstream'
H="$(newhome diverged-given)"
OUT="$($BOUND bash "$SCRIPT" --repo-url "$DEV" --repo-dir "$CACHE2" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'a --repo-dir that cannot be updated: exits 0' code_is 0
check 'a --repo-dir that cannot be updated: says it is left as it is' says 'could not be updated (diverged, shallow, or offline). It is yours and is left as it is'
check 'a --repo-dir that cannot be updated: nothing in it is lost' has "$CACHE2/not-committed-work"
check 'a --repo-dir that cannot be updated: its own commit is still there' test "$(git -C "$CACHE2" log -1 --format=%s)" = 'a local commit'
check 'a --repo-dir that cannot be updated: the deploy comes from the address' has "$H/skills/zz-other-source/SKILL.md"
# And when it is a folder with something else in it.
mkdir -p "$WORK/named-other"; echo keep > "$WORK/named-other/mine.txt"
H="$(newhome notclone-given)"
OUT="$($BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/named-other" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
check 'a --repo-dir that is no clone: exits 0' code_is 0
check 'a --repo-dir that is no clone: says it is left as it is' says 'is not a git clone. It is yours and is left as it is'
check 'a --repo-dir that is no clone: nothing in it is lost' test "$(cat "$WORK/named-other/mine.txt")" = keep
check 'a --repo-dir that is no clone: the gates are installed' has "$H/agents/cyber-sentinel.md"
git -C "$DEV" reset -q --hard HEAD~2

CASE='a clone that fails, with a password in the address'
OUT="$($BOUND bash "$SCRIPT" --repo-url 'https://user:secretpw@127.0.0.1:1/x?token=qsecret' --repo-dir "$WORK/cache-noclone" \
  --claude-dir "$(newhome noclone)" </dev/null 2>&1)"; CODE=$?
check 'fails' not_code 0
check 'says which address' says 'https://127.0.0.1:1/x is reachable'
check 'without the password' silent 'secretpw'
check 'or the query' silent 'qsecret'
if command -v ssh >/dev/null 2>&1; then
  OUT="$($BOUND bash "$SCRIPT" --repo-url 'ssh://git@127.0.0.1:1/x' --repo-dir "$WORK/cache-noclone" --claude-dir "$(newhome noclone-ssh)" </dev/null 2>&1)"; CODE=$?
  check 'a bare ssh user is no secret: fails' not_code 0
  check "a bare ssh user is no secret: git's own reason is shown" says 'port 1'
  check 'a bare ssh user is no secret: the address is named without the user' says 'ssh://127.0.0.1:1/x is reachable'
else
  printf '  skip  a bare ssh user is no secret: needs ssh\n'
fi
for u in 'https://127.0.0.1:1/x?user=a@atsecret' 'https://user:pw?atsecret@127.0.0.1:1/x' 'https://user:pw/atsecret@127.0.0.1:1/x' 'https://127.0.0.1:1/x#a@atsecret'; do
  OUT="$($BOUND bash "$SCRIPT" --repo-url "$u" --repo-dir "$WORK/cache-noclone" --claude-dir "$(newhome noclone-at)" </dev/null 2>&1)"; CODE=$?
  check "an @ after the host part hides the address ($u): fails" not_code 0
  check "an @ after the host part hides the address ($u): nothing of it is shown" silent 'atsecret'
  check "an @ after the host part hides the address ($u): says so" says '<address hidden> is reachable'
done

if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  V="$(cd "$(mktemp -d /tmp/noe-review-test.XXXXXX)" && pwd -P)"; chmod 755 "$V"
  trap 'rm -rf "$WORK" "${OTHER:-}" "${O:-}" "${R:-}" "$V"' EXIT
  mkdir -p "$V/drop"; chmod 777 "$V/drop"
  NUID="$(id -u nobody)"; NGID="$(id -g nobody)"
  stand_in() {  # directory, name, script lines
    write "$1/$2" '#!/bin/sh' "${@:3}"; chmod 755 "$1" "$1/$2"
  }
  their_home() {  # name → an install that belongs to nobody
    mkdir -p "$V/$1/.claude"; chown -R nobody "$V/$1"; printf '%s' "$V/$1/.claude"
  }
  review_run() {  # arguments of the deploy script; variables are set by the caller
    OUT="$($BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" "$@" </dev/null 2>&1)"; CODE=$?
  }

  CASE='a find without -gid, as BusyBox has'
  stand_in "$V/nogid" find 'for a in "$@"; do [ "$a" = -gid ] && { echo "find: unrecognized: -gid" >&2; exit 1; }; done' \
    "exec $(command -v find) \"\$@\""
  mkdir -p "$V/grp"; chgrp 1234 "$V/grp"; chmod 775 "$V/grp"
  PATH="$V/nogid:$PATH" deploy "$V/grp/.claude"
  check 'a directory another group can write to is refused' code_is 4
  check 'nothing is written there' lacks "$V/grp/.claude"
  stand_in "$V/nofind" find "for a in \"\$@\"; do [ \"\$a\" = '$V/grp' ] && exit 1; done" "exec $(command -v find) \"\$@\""
  chmod 755 "$V/grp"
  PATH="$V/nofind:$PATH" deploy "$V/grp/.claude"
  check 'a find that fails counts as open' code_is 4

  CASE='a stage that cannot be removed'
  stand_in "$V/rmbin" rm 'for last in "$@"; do :; done' \
    "case \"\$last\" in /tmp/noe-deploy.*) [ -e '$V/drop/rm' ] || echo \"\$last\" > '$V/drop/rm'; [ \"\$last\" != \"\$(cat '$V/drop/rm')\" ] || exit 1;; esac" \
    "exec $(command -v rm) \"\$@\""
  H="$(their_home stuck)"; H2="$(newhome after-stuck)"
  PATH="$V/rmbin:$PATH" deploy "$H" --claude-dir "$H2"
  check 'the run goes on' code_is 0
  check 'the next install is deployed' has "$H2/agents/code-reviewer.md"
  check 'says what is left' says 'remove it by hand'
  left="$(cat "$V/drop/rm" 2>/dev/null || true)"
  check 'the source in it was taken back' grep -q '^drwx------.* root ' <<<"$(ls -ld "${left:-/nonexistent}/src" 2>/dev/null)"
  case "$left" in /tmp/noe-deploy.*) rm -rf "${left:?}";; esac

  CASE='a manifest of another account where root starts a deploy'
  mkdir -p "$V/proj/.claude-plugin"; chown -R nobody "$V/proj"
  write "$V/private.json" '{"name": "noe"}'; chmod 600 "$V/private.json"
  ln -s "$V/private.json" "$V/proj/.claude-plugin/plugin.json"
  stand_in "$V/grepbin" grep "for a in \"\$@\"; do [ \"\$a\" = '$V/proj/.claude-plugin/plugin.json' ] && echo opened >> '$V/drop/opened'; done" \
    "exec $(command -v grep) \"\$@\""
  H="$(newhome root-own)"; write "$H/CLAUDE.md" 'nothing here'
  DEPLOY_CWD="$V/proj" PATH="$V/grepbin:$PATH" dev_deploy "$H"
  check 'exits 0' code_is 0
  check 'root does not open it' lacks "$V/drop/opened"

  # As on macOS, where nobody is 4294967294 and BSD chown refuses the number.
  CASE='a chown that refuses the number of an account'
  stand_in "$V/bsdown" chown "for a in \"\$@\"; do case \"\$a\" in $NUID|$NUID:*|*:$NGID) echo 'chown: illegal group name' >&2; exit 1;; esac; done" \
    "exec $(command -v chown) \"\$@\""
  stand_in "$V/bsdown" chgrp "for a in \"\$@\"; do [ \"\$a\" = $NGID ] && { echo 'chgrp: illegal group name' >&2; exit 1; }; done" \
    "exec $(command -v chgrp) \"\$@\""
  H="$(their_home bsd-ids)"
  PATH="$V/bsdown:$PATH" deploy "$H"
  check 'is still handed over, by name' code_is 0
  check 'the gates are installed' has "$H/agents/code-reviewer.md"

  CASE='a stage that cannot be handed over'
  stand_in "$V/nochown" chown 'case "$*" in */noe-deploy.*) echo "chown: refused" >&2; exit 1;; esac' "exec $(command -v chown) \"\$@\""
  H="$(their_home no-chown)"; H2="$(newhome after-no-chown)"
  PATH="$V/nochown:$PATH" deploy "$H" --claude-dir "$H2"
  check 'that install is not deployed, exit 4' code_is 4
  check 'says why' says 'could not be prepared'
  check 'the next install is deployed' has "$H2/agents/code-reviewer.md"

  # The group of an account's own, as on Ubuntu, and one shared by primary group.
  CASE='a group-writable install of an account'
  H="$(their_home upg)"; chgrp -R "$(id -gn nobody)" "$V/upg"; chmod -R 775 "$V/upg"
  stand_in "$V/upgbin" id '[ "$*" = "-gn nobody" ] && { echo nobody; exit 0; }' "exec $(command -v id) \"\$@\""
  stand_in "$V/upgbin" getent "[ \"\$*\" = 'group $NGID' ] && { echo 'nobody:x:$NGID:'; exit 0; }" \
    "[ \"\$*\" = passwd ] && { cat '$V/accounts'; exit 0; }" "exec $(command -v getent || echo false) \"\$@\""
  write "$V/accounts" "nobody:x:$NUID:$NGID::/nonexistent:/bin/false"
  PATH="$V/upgbin:$PATH" deploy "$H"
  check 'a group of its own is accepted' code_is 0
  write "$V/accounts" "nobody:x:$NUID:$NGID::/nonexistent:/bin/false" "peer:x:4242:$NGID::/nonexistent:/bin/sh"
  PATH="$V/upgbin:$PATH" deploy "$H"
  check 'one that another account has as primary group is not' code_is 4

  CASE='files root would run or read that anyone can write to'
  write "$V/wbin/claude" '#!/bin/sh' "echo ran >> '$V/drop/claude-ran'" 'echo 9.9.9'
  chmod 755 "$V/wbin"; chmod 777 "$V/wbin/claude"
  PATH="$V/wbin:$PATH" deploy "$(newhome wfile)"
  check 'such a claude is not run' lacks "$V/drop/claude-ran"
  check 'says so' says "Not running claude: $V/wbin/claude"
  mkdir -p "$V/whome"; write "$V/whome/.gitconfig" '[core]'; chmod 666 "$V/whome/.gitconfig"
  HOME="$V/whome" review_run --claude-dir "$(newhome wcfg)"
  check 'such a git settings file is not used' says "git runs without root's global settings"

  CASE='a git too old for GIT_CONFIG_GLOBAL'
  mkdir -p "$V/theirs/tpl/hooks" "$V/oldhome"
  write "$V/theirs/tpl/hooks/post-checkout" '#!/bin/sh' "echo ran > '$V/drop/hook'"
  chmod +x "$V/theirs/tpl/hooks/post-checkout"
  write "$V/theirs/gitconfig" '[init]' "  templateDir = $V/theirs/tpl"
  chown -R nobody "$V/theirs"; ln -s "$V/theirs/gitconfig" "$V/oldhome/.gitconfig"
  stand_in "$V/oldgit" git '[ "$1" = --version ] && { echo "git version 2.25.1"; exit 0; }' \
    "echo \"\$HOME\" >> '$V/drop/git-home'" 'unset GIT_CONFIG_GLOBAL' "exec $(command -v git) \"\$@\""
  H="$(newhome old-git)"
  OUT="$(HOME="$V/oldhome" PATH="$V/oldgit:$PATH" $BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache-oldgit" --claude-dir "$H" </dev/null 2>&1)"; CODE=$?
  check 'exits 0' code_is 0
  check 'the hook is not run' lacks "$V/drop/hook"
  check 'git has a private HOME' grep -q '/noe-githome\.' "$V/drop/git-home"

  CASE='GIT_ variables without sudo'
  OUT="$(GIT_TEMPLATE_DIR="$V/theirs/tpl" $BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache-su" --claude-dir "$(newhome su-env)" </dev/null 2>&1)"; CODE=$?
  check 'are dropped too' grep -q 'Run as root: not using .*GIT_TEMPLATE_DIR' <<<"$OUT"
  check 'the hook is not run' lacks "$V/drop/hook"

  CASE='what a refusal says'
  mkdir -p "$V/two/mine/.claude" "$V/tmp-theirs"
  chown 54321 "$V/two"; chown -R nobody "$V/two/mine" "$V/tmp-theirs"
  deploy "$V/two/mine/.claude"
  check 'two accounts are named as the reason' says 'two accounts other than root control the path'
  OUT="$(TMPDIR="$V/tmp-theirs" $BOUND bash "$SCRIPT" --repo-url "$ROOT" --repo-dir "$WORK/cache" --claude-dir "$(newhome tmp-said)" </dev/null 2>&1)"; CODE=$?
  check 'a replaced TMPDIR is said' says "TMPDIR ($V/tmp-theirs) is not root's alone; using /tmp."

  # What rsync prints is what the account's run prints.
  CASE='output of a handed-over run that does not stop'
  stand_in "$V/loud" rsync "if [ \"\$(id -u)\" != 0 ]; then head -c 5000000 /dev/zero | tr '\\0' x; exec sleep 40; fi" \
    "exec $(command -v rsync) \"\$@\""
  H="$(their_home loud)"; t0=$SECONDS
  PATH="$V/loud:$PATH" review_run --claude-dir "$H"
  check 'the run is ended' test "$((SECONDS - t0))" -lt 30
  check 'is reported as not deployed' code_is 1
  check 'says why' says 'wrote more than 4 MB of output'

  CASE='bidi controls in the output of a handed-over run'
  stand_in "$V/bidi" rsync 'if [ "$(id -u)" != 0 ]; then printf '\''BIDI:\342\200\256A\342\201\246B\342\200\223\342\201\251C\n'\''; fi' \
    "exec $(command -v rsync) \"\$@\""
  stand_in "$V/noperl" perl 'exit 127'
  H="$(their_home bidi)"; WANT="BIDI:AB$(printf '\342\200\223')C"
  bidi_line() { LC_ALL=C grep -a '^BIDI:' <<<"$OUT" | head -n 1; }
  PATH="$V/bidi:$PATH" deploy "$H"
  check 'are removed, other text kept' test "$(bidi_line)" = "$WANT"
  if command -v setsid >/dev/null 2>&1 || ! { : </dev/tty; } 2>/dev/null; then
    PATH="$V/noperl:$V/bidi:$PATH" deploy "$H"
    check 'without perl, nothing outside ASCII gets through' test "$(bidi_line)" = 'BIDI:???A???B??????C'
  else
    printf '  skip  %s, without perl: needs setsid, or no terminal\n' "$CASE"
  fi

  CASE='an encoded colon in the mirror address'
  stand_in "$V/urlbin" rsync "if [ \"\$(id -u)\" != 0 ]; then echo \"\${NOE_OFFICIAL_SKILLS_URL-unset}\" > '$V/drop/url'; fi" \
    "exec $(command -v rsync) \"\$@\""
  H="$(their_home url)"
  NOE_OFFICIAL_SKILLS_URL='ssh://user%3Asecret@127.0.0.1/skills' PATH="$V/urlbin:$PATH" review_run --claude-dir "$H"
  check 'is held back' grep -qx unset "$V/drop/url"

  # An ACL long enough that a reader which stops early would end the writers.
  CASE='a long macOS ACL'
  if ! command -v getfacl >/dev/null 2>&1; then
    mkdir -p "$V/longacl"
    awk 'BEGIN { for (i = 0; i < 20000; i++) printf " %d: user:nobody allow add_file,search\n", i }' > "$V/entries"
    chmod 644 "$V/entries"
    stand_in "$V/macls" ls 'for last in "$@"; do :; done' \
      "if [ \"\$last\" = '$V/longacl' ] && [ \"\$1\" = -ld ]; then echo 'drwxr-xr-x+ 2 root wheel 64 x'; exit 0; fi" \
      "if [ \"\$last\" = '$V/longacl' ] && [ \"\$1\" = -lde ]; then cat '$V/entries'; exit 0; fi" \
      "exec $(command -v ls) \"\$@\""
    PATH="$V/macls:$PATH" deploy "$V/longacl/.claude"
    check 'still refuses' code_is 4
  else
    printf '  skip  %s: getfacl is what reads an ACL here\n' "$CASE"
  fi
else
  printf '  skip  root cases of the review: need root, the nobody account and runuser or sudo\n'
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

# ── Locally edited skills (KI-047) ──────────────────────────────────────────

# The fingerprint as the spec words it, written apart from the deploy's own.
sha_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -c1-64; else shasum -a 256 | cut -c1-64; fi
}
print_of() {  # skill folder
  ( cd "$1" && find . -type f ! -name .DS_Store | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r f; do
      printf '%s  %s\n' "$(LC_ALL=C tr -d '\r' < "$f" | sha_of)" "$f"
    done ) | sha_of
}
snapshot() { rm -rf "$WORK/snap"; cp -Rp "$1" "$WORK/snap"; }
unchanged() { diff -r "$WORK/snap" "$1" >/dev/null 2>&1; }

# A second source: this repo with one skill and one gate changed, a skill with a
# dot in its name, and a published list with an older humanizer between lines
# that must be ignored.
KSRC="$WORK/ki-src"
git clone -q "$ROOT" "$KSRC"
write "$WORK/older/SKILL.md" '---' 'name: humanizer' '---' 'an older published version'
write "$WORK/edited/SKILL.md" '---' 'name: humanizer' '---' 'edited by hand'
OLDER="$(print_of "$WORK/older")"; EDITED="$(print_of "$WORK/edited")"
printf '\nchanged in the second source\n' >> "$KSRC/skills/quick-fix/SKILL.md"
printf '\nchanged in the second source\n' >> "$KSRC/agents/code-reviewer.md"
write "$KSRC/skills/zz.dot-name/SKILL.md" '---' 'name: zz.dot-name' '---'
write "$KSRC/scripts/published-skills.txt" '# fixture' 'not a line' \
  "$EDITED humanizer and more" "$EDITED  humanizer" "$(printf '%s' "$EDITED" | tr 'a-f' 'A-F') HUMANIZER" \
  "${EDITED%?} humanizer" "$OLDER humanizer"
git -C "$KSRC" add -A
git -C "$KSRC" -c user.name=test -c user.email=test@example.invalid commit -qm second
second() {  # home, extra arguments: deploy the second source
  local home="$1"; shift
  deploy "$home" --repo-url "$KSRC" --repo-dir "$WORK/ki-cache" "$@"
}
installed() { local h; h="$(newhome "$1")"; deploy "$h"; printf '%s' "$h"; }
edit_skill() { printf '\nedited by hand\n' >> "$1/skills/$2/SKILL.md"; }
skill_is() { diff -r "$2/skills/$3" "$1/skills/$3" >/dev/null 2>&1; }  # home, source, name

CASE='an edited skill stops the deploy'
H="$(installed ki-stop)"; edit_skill "$H" humanizer; snapshot "$H"
second "$H"
check 'exits 5' code_is 5
check 'names the skill' says "Locally edited skill 'humanizer'"
check 'shows how to compare' says 'diff -r '
check 'names --keep-local-skills' says '--keep-local-skills'
check 'names --replace-local-skills' says '--replace-local-skills'
check 'says nothing was changed' says 'Nothing in this install was changed'
check 'nothing in the install is changed' unchanged "$H"
second "$H" --force-wipe
check 'a forced refresh stops too' code_is 5
check 'and changes nothing' unchanged "$H"
second "$H" --keep-local-skills --replace-local-skills
check 'both flags: exits 1' code_is 1
check 'both flags: nothing is changed' unchanged "$H"

CASE='--keep-local-skills'
PRINT_BEFORE="$(grep ' humanizer$' "$H/.noe-skill-prints" 2>/dev/null)"
second "$H" --keep-local-skills --strict
check 'exits 0' code_is 0
check 'the edited skill is unchanged' skill_is "$H" "$WORK/snap" humanizer
check 'another skill is updated' grep -qF 'changed in the second source' "$H/skills/quick-fix/SKILL.md"
check 'the agents are updated' grep -qF 'changed in the second source' "$H/agents/code-reviewer.md"
check 'the summary names the kept skill' says "Kept as edited locally: skill 'humanizer'"
check 'it keeps its line of installed versions' test "$(grep ' humanizer$' "$H/.noe-skill-prints")" = "$PRINT_BEFORE"
second "$H" --keep-local-skills --force-wipe
check 'a forced refresh exits 0' code_is 0
check 'and leaves the kept skill' skill_is "$H" "$WORK/snap" humanizer

CASE='--replace-local-skills'
second "$H" --replace-local-skills
check 'exits 0' code_is 0
check 'reports it' says "Replaced skill 'humanizer', which was edited locally"
check 'the backup holds the edited copy' grep -rqF 'edited by hand' "$H/backups"
check 'the skill is the source'\''s' skill_is "$H" "$KSRC" humanizer
edit_skill "$H" humanizer
second "$H" --replace-local-skills --force-wipe
check 'with --force-wipe: exits 0' code_is 0
check 'with --force-wipe: reports it' says "Replaced skill 'humanizer', which was edited locally"
check 'with --force-wipe: redeployed' skill_is "$H" "$KSRC" humanizer

CASE='what the deploy records as installed'
H="$(installed ki-prints)"
check 'a line for every installed skill' test "$(grep -cE '^[0-9a-f]{64} ' "$H/.noe-skill-prints")" -eq "$(find "$H/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)"
check 'the line is the fingerprint of the folder' grep -qxF "$(print_of "$H/skills/release-cycle") release-cycle" "$H/.noe-skill-prints"
check 'and is the one the list generator writes' grep -qxF "$(grep ' release-cycle$' "$H/.noe-skill-prints")" "$ROOT/scripts/published-skills.txt"

CASE='an older published version'
rm -rf "$H/skills/humanizer"; cp -R "$WORK/older" "$H/skills/humanizer"
second "$H"
check 'is replaced without a stop' code_is 0
check 'silently' silent 'Replaced '
check 'with the source'\''s' skill_is "$H" "$KSRC" humanizer
H="$(newhome ki-older-unnamed)"; mkdir -p "$H/skills"; cp -R "$WORK/older" "$H/skills/humanizer"
write "$H/skills/humanizer/.DS_Store" 'finder'
second "$H"
check 'one no deploy recorded is adopted: exits 0' code_is 0
check 'and silently' silent 'Replaced '
check 'and is now the source'\''s' skill_is "$H" "$KSRC" humanizer

CASE='the version the last deploy installed'
H="$(installed ki-last)"
write "$H/skills/humanizer/SKILL.md" 'from an unreleased branch'
write "$H/skills/humanizer/dropped.md" 'a file that version had'
write "$H/.noe-skill-prints" "$(print_of "$H/skills/humanizer") humanizer"
deploy "$H"
check 'is replaced without a stop' code_is 0
check 'no file of it stays' lacks "$H/skills/humanizer/dropped.md"

CASE='garbled lists'
H="$(installed ki-garbled)"
cp "$WORK/edited/SKILL.md" "$H/skills/humanizer/SKILL.md"
write "$H/.noe-skill-prints" 'rubbish' "$EDITED" "$EDITED humanizer trailing" "x$EDITED humanizer"
second "$H"
check 'bad lines are ignored and the edit still stops' code_is 5

CASE='your own skill with our name, never deployed'
H="$(newhome ki-own)"; write "$H/skills/humanizer/SKILL.md" 'my own humanizer'
snapshot "$H"
deploy "$H"
check 'exits 5' code_is 5
check 'nothing is changed or added' unchanged "$H"
deploy "$H" --keep-local-skills
check 'kept: exits 0' code_is 0
check 'kept: left as it is' grep -qxF 'my own humanizer' "$H/skills/humanizer/SKILL.md"
check 'kept: the manifest does not claim it' test -z "$(grep -x humanizer "$H/.noe-manifest-skills")"

CASE='what counts as an edit'
H="$(installed ki-edges)"; S="$H/skills/release-cycle"
for f in "$S/SKILL.md" "$H/skills/humanizer/SKILL.md"; do
  awk '{ printf "%s\r\n", $0 }' "$f" > "$WORK/crlf-skill"; cp "$WORK/crlf-skill" "$f"
done
write "$S/.DS_Store" 'finder'
deploy "$H"
check 'line endings and .DS_Store are not' code_is 0
write "$S/added.md" 'mine'
deploy "$H"
check 'an added file is' code_is 5
rm "$S/added.md" "$S/SKILL.md"
deploy "$H"
check 'a deleted file is' code_is 5
deploy "$H" --replace-local-skills
write "$WORK/ki-outside/target.md" 'outside'
rm "$S/SKILL.md"; ln -s "$WORK/ki-outside/target.md" "$S/SKILL.md"
deploy "$H"
check 'a link inside the skill is' code_is 5
deploy "$H" --replace-local-skills
check 'replacing it exits 0' code_is 0
check 'nothing is written through it' grep -qxF 'outside' "$WORK/ki-outside/target.md"
check 'and the file is a file again' test ! -L "$S/SKILL.md"
H="$(newhome ki-dot)"; second "$H"; edit_skill "$H" zz.dot-name
second "$H"
check 'a name with a dot and a dash: exits 5' code_is 5
check 'and is named' says "Locally edited skill 'zz.dot-name'"
second "$H" --keep-local-skills
check 'and can be kept' grep -qF 'edited by hand' "$H/skills/zz.dot-name/SKILL.md"

CASE='no SHA-256 tool'
H="$(newhome ki-nohash)"; second "$H"
rm -rf "$H/skills/humanizer"; cp -R "$WORK/older" "$H/skills/humanizer"
mkdir -p "$WORK/nohash"
for t in sha256sum shasum openssl; do write "$WORK/nohash/$t" '#!/bin/sh' 'exit 127'; chmod +x "$WORK/nohash/$t"; done
snapshot "$H"
PATH="$WORK/nohash:$PATH" second "$H"
check 'fails closed' code_is 5
check 'says why' says 'No working SHA-256 tool'
check 'changes nothing' unchanged "$H"
H="$(newhome ki-nohash-same)"; second "$H"
PATH="$WORK/nohash:$PATH" second "$H"
check 'identical skills still deploy' code_is 0

CASE='two installs, one with an edited skill'
H="$(installed ki-two-a)"; edit_skill "$H" humanizer; H2="$(newhome ki-two-b)"
deploy "$H" --claude-dir "$H2"
check 'exits 5' code_is 5
check 'the other one is deployed' has "$H2/skills/release-cycle/SKILL.md"
check 'the edited one is left' grep -qF 'edited by hand' "$H/skills/humanizer/SKILL.md"

CASE='an edited skill in an install of another account'
if [[ "$(id -u)" -eq 0 ]] && id nobody >/dev/null 2>&1 \
   && { command -v runuser >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; }; then
  K="$(cd "$(mktemp -d /tmp/noe-handoff-test3.XXXXXX)" && pwd -P)"; chmod 755 "$K"
  trap 'rm -rf "$WORK" "${OTHER:-}" "${O:-}" "$K"' EXIT
  H="$K/home/.claude"; mkdir -p "$H"; chown -R nobody "$K/home"
  second "$H"
  edit_skill "$H" humanizer
  second "$H"
  check 'exits 5' code_is 5
  check 'the run that handed over says why' says 'stopped with exit code 5: it holds locally edited skills'
  second "$H" --keep-local-skills
  check '--keep-local-skills reaches it' code_is 0
  check 'the skill is kept' grep -qF 'edited by hand' "$H/skills/humanizer/SKILL.md"
  check 'the summary names it' says "Kept as edited locally: skill 'humanizer'"
  second "$H" --replace-local-skills
  check '--replace-local-skills reaches it' code_is 0
  check 'the skill is replaced' skill_is "$H" "$KSRC" humanizer
  rm -rf "$H/skills/humanizer"; cp -R "$WORK/older" "$H/skills/humanizer"; chown -R nobody "$H/skills/humanizer"
  second "$H"
  check 'the published list reaches it' code_is 0
else
  printf '  skip  %s: needs root, runuser or sudo, and the nobody account\n' "$CASE"
fi

CASE='the list of published skills'
check 'is what the generator writes' bash "$ROOT/scripts/gen-published-skills.sh" --check
git clone -q "$ROOT" "$WORK/ki-gen"
cp "$ROOT/scripts/gen-published-skills.sh" "$WORK/ki-gen/scripts/"
bash "$WORK/ki-gen/scripts/gen-published-skills.sh" >/dev/null
check 'passes right after it was written' bash "$WORK/ki-gen/scripts/gen-published-skills.sh" --check
printf '\nchanged\n' >> "$WORK/ki-gen/skills/humanizer/SKILL.md"
OUT="$(bash "$WORK/ki-gen/scripts/gen-published-skills.sh" --check 2>&1)"; CODE=$?
check '--check fails after a skill file changes' code_is 1
check 'and says so' says 'is stale'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[[ "$fail" -eq 0 ]]
