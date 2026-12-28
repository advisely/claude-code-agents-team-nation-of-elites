#!/usr/bin/env bash
set -euo pipefail

# Nation of Elites - Agents Deployment Script
# End-to-end: clone/pull → sanitize → deploy → validate
#
# Usage:
#   bash scripts/deploy_agents.sh [--repo-url <url>] [--repo-dir <dir>]
#                                 [--claude-dir <dir>]... [--all-homes]
#                                 [--list-homes] [--force-wipe]
#                                 [--with-official-skills] [--strict]
#                                 [--keep-local-skills | --replace-local-skills]
#
# Locally edited skills:
#   A skill folder in an install is locally edited when its content is none of:
#   the version being deployed, a version this toolkit has published
#   (scripts/published-skills.txt in the source), or the version the last deploy
#   installed there (<claude dir>/.noe-skill-prints). Line endings and
#   .DS_Store, Thumbs.db and desktop.ini do not count. An install that holds
#   one is not deployed: nothing in it is changed, the other installs still
#   are, and the run ends with exit code 5. When installs fail for different
#   reasons, the first failure decides the code.
#     --keep-local-skills     leave those skills as they are, deploy the rest
#                             (also exempts them from --force-wipe). A skill the
#                             toolkit no longer ships is still removed, after
#                             the backup of the skills folder
#     --replace-local-skills  back each one up, then replace it
#   --force-wipe alone does not override the stop.
#
# Choosing the target install:
#   Claude Code may be run as your user, as root, or as several accounts on the
#   same box — and $HOME resolves differently in each. Deploying to the wrong one
#   "succeeds" against an install nobody runs, which is silent and confusing.
#   Precedence:
#     1. --claude-dir <dir>      explicit, always wins; repeat it for several
#                                (not together with --all-homes)
#     2. $CLAUDE_CONFIG_DIR      Claude Code's own env var, honoured if set
#     3. $SUDO_USER's home       under sudo, $HOME is /root but you rarely mean it
#     4. $HOME/.claude           the ordinary case
#
#   --list-homes  shows every install found and when each was last actually used
#   --all-homes   deploys to every install that has real Claude history
#
#   Run as root, an install that belongs to another account is deployed AS
#   that account (runuser, sudo or setpriv), with a clean environment and
#   without root's terminal. It runs this script from a root-owned place it can
#   read but not change, on a copy of the source that is its own. Root itself
#   never writes into a home it does not own, so nothing planted there (a link,
#   a crafted manifest) can reach a file outside it, and the files end up owned
#   by the account that actually runs Claude. An install that cannot be handed
#   over is not deployed, and the run ends with exit code 4.
#
# Defaults:
#   --repo-url  https://github.com/advisely/claude-code-agents-team-nation-of-elites.git
#   --repo-dir  "$HOME/.cache/nation-of-elites"
#
# Notes:
# - Data-safe by design: ~/.claude/projects (Claude Code memory + session
#   transcripts), settings.json, commands/, plugins/, and credentials are NEVER
#   touched. The Claude Code binary/install is never touched either.
# - Deletion is MANIFEST-SCOPED: the deploy records every file it installs in
#   ~/.claude/.noe-manifest-agents and ~/.claude/.noe-manifest-skills, and only
#   ever removes paths it previously installed itself. Agents and skills you
#   authored yourself, and Anthropic's official skills, are never deleted.
# - Every destructive step takes a timestamped backup under ~/.claude/backups
#   first, so an unexpected removal is always recoverable.
# - Use --force-wipe to force-refresh deployed content: it removes only the
#   agents and skills THIS deploy manages, then redeploys.
# - Every deploy ends with an OVERLAP CHECK: this repo also installed as a
#   plugin, a same-named skill, agent or command from another plugin or from
#   you, and any same-named file this deploy had to replace (backed up first).
#   Overlaps are warnings; --strict turns them into exit code 3.
# - Anthropic's official skills (pdf, docx, ...) are NOT installed by default:
#   Claude already provides them on most setups, and a second copy lists each
#   one twice. --with-official-skills installs the ones that are missing, from
#   github.com/anthropics/skills (or NOE_OFFICIAL_SKILLS_URL, for a mirror).
#   A run handed to another account does not get a mirror or proxy address
#   that holds a password, a query or a fragment. A token inside the path of
#   an address cannot be recognised: do not put one there.
# - WSL2 Windows Explorer path to validate: \\wsl.localhost\Ubuntu\home\<USER>\.claude

REPO_URL_DEFAULT="https://github.com/advisely/claude-code-agents-team-nation-of-elites.git"
REPO_DIR_DEFAULT="$HOME/.cache/nation-of-elites"

REPO_URL="$REPO_URL_DEFAULT"
REPO_DIR="$REPO_DIR_DEFAULT"
REPO_DIR_GIVEN=false
FORCE_WIPE=false
WITH_OFFICIAL_SKILLS=false
STRICT=false
CLAUDE_DIR_ARGS=()
STAGED_SOURCE=""   # internal: set when root hands one install to its owner
PROJECT_DIR_ARG="" # internal: where the handing-over run was started from
START_DIR="$(pwd -P 2>/dev/null || pwd)"
KEEP_LOCAL=false
REPLACE_LOCAL=false
SHOWN_SOURCE=""    # internal: the source a handed-over run names in messages
ALL_HOMES=false
LIST_HOMES=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo-url)
      REPO_URL="${2:-}"; shift 2;;
    --repo-dir)
      REPO_DIR="${2:-}"; REPO_DIR_GIVEN=true; shift 2;;
    --claude-dir)
      [[ -n "${2:-}" ]] || { echo "--claude-dir needs a directory" >&2; exit 1; }
      CLAUDE_DIR_ARGS+=("$2"); shift 2;;
    --staged-source)
      STAGED_SOURCE="${2:-}"; shift 2;;
    --project-dir)
      PROJECT_DIR_ARG="${2:-}"; shift 2;;
    --all-homes)
      ALL_HOMES=true; shift;;
    --list-homes)
      LIST_HOMES=true; shift;;
    --force-wipe)
      FORCE_WIPE=true; shift;;
    --with-official-skills)
      WITH_OFFICIAL_SKILLS=true; shift;;
    --strict)
      STRICT=true; shift;;
    --keep-local-skills)
      KEEP_LOCAL=true; shift;;
    --replace-local-skills)
      REPLACE_LOCAL=true; shift;;
    --shown-source)
      SHOWN_SOURCE="${2:-}"; shift 2;;
    -h|--help)
      sed -n '1,80p' "$0"; exit 0;;
    *)
      echo "Unknown argument: $1" >&2; exit 1;;
  esac
done

if [[ "$KEEP_LOCAL" == true && "$REPLACE_LOCAL" == true ]]; then
  echo "Use --keep-local-skills or --replace-local-skills, not both." >&2; exit 1
fi

if [[ "$ALL_HOMES" == true && ${#CLAUDE_DIR_ARGS[@]} -gt 0 ]]; then
  echo "Use --all-homes or --claude-dir, not both." >&2; exit 1
fi

# A path is handled line by line in places, so one with a control character in
# it would be judged as something else. Refused before anything looks at it.
has_ctrl() { local LC_ALL=C; [[ "$1" == *[[:cntrl:]]* ]]; }
for _name in HOME TMPDIR XDG_CONFIG_HOME CLAUDE_CONFIG_DIR REPO_DIR; do
  if has_ctrl "${!_name:-}"; then echo "Refused: $_name holds a control character." >&2; exit 1; fi
done
for _dir in ${CLAUDE_DIR_ARGS[@]+"${CLAUDE_DIR_ARGS[@]}"}; do
  if has_ctrl "$_dir"; then echo "Refused: a --claude-dir holds a control character." >&2; exit 1; fi
done

require() { command -v "$1" >/dev/null 2>&1 || { echo "Missing dependency: $1" >&2; exit 1; }; }
require git
require rsync

# Set when git must not see root's own settings files and is too old for
# GIT_CONFIG_GLOBAL: it then gets this empty HOME.
PRIVATE_GIT_HOME=""
git() {
  if [[ -z "$PRIVATE_GIT_HOME" ]]; then command git "$@"; return; fi
  ( unset XDG_CONFIG_HOME; export HOME="$PRIVATE_GIT_HOME"; command git "$@" )
}
# 0 when git is known to honour GIT_CONFIG_GLOBAL (2.32 on).
git_has_config_global() {
  local v
  v="$(command git --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
  version_ge "$v" 2.32.0
}

# This script, by absolute path, so it can be copied for a hand-off.
SELF="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/$(basename "$0")"

# GNU and BSD (macOS) spell stat differently, and getent is Linux-only.
if stat -c %Y / >/dev/null 2>&1; then STAT_FLAVOR=gnu; else STAT_FLAVOR=bsd; fi
mtime_of() {  # seconds since the epoch, or 0
  if [[ "$STAT_FLAVOR" == gnu ]]; then stat -c %Y "$1" 2>/dev/null || echo 0
  else stat -f %m "$1" 2>/dev/null || echo 0; fi
}
owner_of() {  # user name, or nothing
  if [[ "$STAT_FLAVOR" == gnu ]]; then stat -c %U "$1" 2>/dev/null || true
  else stat -f %Su "$1" 2>/dev/null || true; fi
}
uid_of() {  # numeric owner of the path itself (a link is not followed), or nothing
  if [[ "$STAT_FLAVOR" == gnu ]]; then stat -c %u "$1" 2>/dev/null || true
  else stat -f %u "$1" 2>/dev/null || true; fi
}
name_of_uid() {  # account name for a uid, or nothing (BusyBox id takes names only)
  local name
  name="$(id -un "$1" 2>/dev/null || true)"
  if [[ -z "$name" ]] && command -v getent >/dev/null 2>&1; then name="$(getent passwd "$1" 2>/dev/null | cut -d: -f1 || true)"; fi
  if [[ -z "$name" && -r /etc/passwd ]]; then name="$(awk -F: -v uid="$1" '$3 == uid { print $1; exit }' /etc/passwd || true)"; fi
  printf '%s' "$name"
}
gid_of() {  # numeric group of the path itself, or nothing
  if [[ "$STAT_FLAVOR" == gnu ]]; then stat -c %g "$1" 2>/dev/null || true
  else stat -f %g "$1" 2>/dev/null || true; fi
}

# What a run leaves behind when it stops early: the copy made for a hand-off,
# its log, and a private repo cache.
STAGE_DIR=""; PRIVATE_CACHE=""
HANDOFF_PIDFILE=""   # holds the process group of a handed-over run

# Ends everything left in that group. The file is in root's part of the stage.
end_handoff_group() {
  local pg="" i
  [[ -n "$HANDOFF_PIDFILE" && -f "$HANDOFF_PIDFILE" ]] || return 0
  read -r pg < "$HANDOFF_PIDFILE" || true
  [[ "$pg" =~ ^[0-9]+$ ]] && [[ "$pg" -gt 1 ]] || return 0
  kill -TERM -- "-$pg" 2>/dev/null || return 0
  for i in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 -- "-$pg" 2>/dev/null || return 0
    sleep 0.2 2>/dev/null || sleep 1
  done
  kill -KILL -- "-$pg" 2>/dev/null || true
  return 0
}

# The source and HOME in a stage belong to the account, so a process of it can
# keep creating files there. The two directories are taken back first
# (themselves only, never through a link), and a removal that still fails is
# reported and does not end the run.
cleanup_temp_stage() {
  [[ -n "$STAGE_DIR" ]] || return 0
  if [[ "$(id -u)" -eq 0 ]]; then
    # By name from inside the stage, which is root's.
    ( cd -P -- "$STAGE_DIR" 2>/dev/null || exit 0
      for d in src home; do
        [[ -d "$d" && ! -L "$d" ]] || continue
        chown -h 0 "$d" && chmod 700 "$d"
      done ) 2>/dev/null || true
  fi
  rm -rf "$STAGE_DIR" 2>/dev/null || warn "Could not remove $STAGE_DIR; remove it by hand."
  STAGE_DIR=""
  return 0
}

cleanup_temp() {
  local d
  end_handoff_group
  cleanup_temp_stage
  for d in "$PRIVATE_CACHE" "$PRIVATE_GIT_HOME"; do
    [[ -n "$d" ]] || continue
    rm -rf "$d" 2>/dev/null || echo "Could not remove $d; remove it by hand." >&2
  done
  return 0
}
trap cleanup_temp EXIT
trap 'exit 130' INT TERM
home_of() {  # home directory of a user, or nothing
  local user="$1" dir=""
  [[ "$user" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || return 0
  if command -v getent >/dev/null 2>&1; then
    dir="$(getent passwd "$user" 2>/dev/null | cut -d: -f6 || true)"
  fi
  if [[ -z "$dir" ]] && command -v dscl >/dev/null 2>&1; then
    dir="$(dscl . -read "/Users/$user" NFSHomeDirectory 2>/dev/null | sed 's/^NFSHomeDirectory:[[:space:]]*//' || true)"
  fi
  if [[ -z "$dir" ]]; then
    dir="$(eval "printf '%s' ~$user" 2>/dev/null || true)"   # the name was checked above
    [[ "$dir" == /* ]] || dir=""
  fi
  printf '%s' "$dir"
}

# ── Which Claude install are we targeting? ───────────────────────────────────
# `$HOME/.claude` alone is wrong more often than it looks. Under `sudo` it
# resolves to /root while the operator means their own account; on a box where
# Claude Code is run as root, the reverse. Resolve deliberately and say out loud
# which install is being written to.

# Every plausible Claude install on this machine, deduplicated.
discover_claude_homes() {
  # Test seam: with NOE_TEST=1, NOE_TEST_SYSTEM_ROOT stands in for / when the
  # homes of the machine are listed, so a test never touches a real one.
  local sys=""
  if [[ "${NOE_TEST:-}" == 1 ]]; then sys="${NOE_TEST_SYSTEM_ROOT:-}"; fi
  {
    [[ -n "${CLAUDE_CONFIG_DIR:-}" ]] && printf '%s\n' "$CLAUDE_CONFIG_DIR"
    printf '%s\n' "$HOME/.claude"
    if [[ -n "${SUDO_USER:-}" && -n "$(home_of "$SUDO_USER")" ]]; then printf '%s\n' "$(home_of "$SUDO_USER")/.claude"; fi
    printf '%s\n' "$sys/root/.claude"
    for d in "$sys"/home/*/ "$sys"/Users/*/; do [[ -d "$d" ]] && ! has_ctrl "$d" && printf '%s\n' "${d}.claude"; done
  } 2>/dev/null | sed 's://*:/:g' | awk '!seen[$0]++'
}

# May this run look at what is at a path? Root does not follow a link that
# another account controls, unless it ends at something of that same account.
may_probe() {
  [[ "$(id -u)" -eq 0 ]] || return 0
  local abs="$1" path last="" hit
  [[ "$abs" == /* ]] || abs="$PWD/$abs"
  while IFS= read -r path; do
    [[ "$path" != LOOP ]] || return 1
    last="$path"
  done < <(paths_through_links "$abs")
  [[ "$last" != "$abs" ]] || return 0   # no link on the way
  hit="$(controlling_user "$abs")"
  case "$hit" in
    '') return 0;;
    UNSAFE:*|INSIDE:*) return 1;;
  esac
  [[ "$(uid_of "$last")" == "${hit%%:*}" ]]
}
probe() {  # test operator, path
  may_probe "$2" && test "$1" "$2"
}

# An install is "real" if Claude Code has actually run there.
is_real_install() {
  probe -d "$1" && { probe -e "$1/history.jsonl" || probe -d "$1/projects" || probe -f "$1/settings.json"; }
}

# Most recently touched install wins when we have to guess. Probe only artifacts
# a *human using Claude* produces — prompts, transcripts, shell snapshots.
# settings.json is deliberately excluded: `plugin install` rewrites it, which
# would make a dormant install look active the moment you deploy to it.
install_mtime() {
  local d="$1" newest=0 t
  for probe in "$d/history.jsonl" "$d/projects" "$d/sessions" "$d/shell-snapshots" "$d/todos"; do
    probe -e "$probe" || continue
    t=$(mtime_of "$probe")
    (( t > newest )) && newest=$t
  done
  printf '%s' "$newest"
}

report_homes() {
  local now active_dir="" active_t=0 t
  now=$(date +%s)
  printf "\n%s\n" "Claude Code installs detected on this machine:"
  while IFS= read -r d; do
    is_real_install "$d" || continue
    t=$(install_mtime "$d")
    (( t > active_t )) && { active_t=$t; active_dir="$d"; }
  done < <(discover_claude_homes)
  while IFS= read -r d; do
    is_real_install "$d" || continue
    t=$(install_mtime "$d")
    printf "  %-42s last active %-5s %s\n" \
      "$d" "$(( (now - t) / 86400 ))d" \
      "$([[ "$d" == "$active_dir" ]] && echo '<- most recently used')"
  done < <(discover_claude_homes)
  printf '\n'
}

resolve_claude_dir() {
  # 1. An explicit --claude-dir is handled by select_targets and always wins.
  # 2. Claude Code's own env var — if the user set it, honour it.
  if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then printf '%s' "${CLAUDE_CONFIG_DIR%/}"; return; fi
  # 3. Under sudo, $HOME is /root but the operator almost never means /root.
  if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
    local invoker; invoker="$(home_of "$SUDO_USER")"
    if [[ -z "$invoker" ]]; then printf '%s' "$HOME/.claude"; return; fi
    invoker="$invoker/.claude"
    warn "Running under sudo. \$HOME is '$HOME' but you likely mean '$invoker'." >&2
    warn "Targeting '$invoker'. Override with --claude-dir, or use --all-homes." >&2
    printf '%s' "$invoker"; return
  fi
  printf '%s' "$HOME/.claude"
}

AGENTS_SRC="${REPO_DIR}/agents"
SKILLS_SRC="${REPO_DIR}/skills"

# All destination paths derive from the target install, so they are recomputed
# per target rather than fixed at startup — that is what lets --all-homes run
# the same deploy against several installs in one invocation.
# Note: <target>/projects (memory + session transcripts) is intentionally NOT
# referenced here — the deploy never touches user data.
set_target_paths() {
  CLAUDE_DIR="${1%/}"
  AGENTS_DST="$CLAUDE_DIR/agents"
  SKILLS_DST="$CLAUDE_DIR/skills"
  # Manifests record exactly what this deploy installed, so a later run can purge
  # its own stale output without guessing at — or deleting — anything the user
  # put there. Kept outside agents/ and skills/ so they are never mirrored away.
  MANIFEST_AGENTS="$CLAUDE_DIR/.noe-manifest-agents"
  MANIFEST_SKILLS="$CLAUDE_DIR/.noe-manifest-skills"
  SKILL_PRINTS="$CLAUDE_DIR/.noe-skill-prints"
  BACKUP_ROOT="$CLAUDE_DIR/backups"
}

# Fancy colors (fallback to plain if not a TTY)
if [[ -t 1 ]]; then
  BOLD='\033[1m'; DIM='\033[2m'; RESET='\033[0m'
  GREEN='\033[32m'; YELLOW='\033[33m'; MAGENTA='\033[35m'; CYAN='\033[36m'
else
  BOLD=''; DIM=''; RESET=''; GREEN=''; YELLOW=''; MAGENTA=''; CYAN=''
fi

banner() {
  local title="$1"
  printf "\n%s\n" "${MAGENTA}┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓${RESET}"
  printf "%s %s%s%s\n" "${MAGENTA}┃${RESET}" "${BOLD}${title}${RESET}" "${DIM}" ""
  printf "%s\n" "${MAGENTA}┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛${RESET}"
}

info() { printf "${CYAN}➤${RESET} %s\n" "$*"; }
success() { printf "${GREEN}✅${RESET} %s\n" "$*"; }
warn() { printf "${YELLOW}⚠️ ${RESET} %s\n" "$*"; }

# Guard against a mis-set --repo-dir wiping something important. The cache is
# disposable and gets rm -rf'd on corruption, so validate before we ever do.
assert_safe_cache_path() {
  # Callers use this in a command substitution, so stdout is the return channel.
  # Diagnostics must go to stderr or the user sees an exit code and nothing else.
  local path="$1"
  local resolved
  resolved="$(cd "$(dirname "$path")" 2>/dev/null && printf '%s/%s' "$(pwd -P)" "$(basename "$path")")" \
    || resolved="$path"
  resolved="${resolved%/}"
  case "$resolved" in
    ""|"/"|"$HOME"|"$HOME/"|"/root"|"/home"|"/Users")
      warn "Refusing to use '$resolved' as the repo cache directory." >&2
      exit 1
      ;;
  esac

  # Anywhere inside ANY Claude install is off-limits, not just the one being
  # targeted: the cache gets rm -rf'd when it is corrupt, and a stray --repo-dir
  # pointing at e.g. /home/someone/.claude/projects would take that user's
  # memory with it — even though this run never meant to write there.
  local home
  while IFS= read -r home; do
    home="${home%/}"
    [[ -n "$home" ]] || continue
    if [[ "$resolved" == "$home" || "$resolved" == "$home"/* ]]; then
      warn "Refusing to use '$resolved' as the repo cache directory (inside Claude install $home)." >&2
      exit 1
    fi
  done < <(discover_claude_homes)

  printf '%s' "$resolved"
}

# Timestamped copy of anything we are about to delete from. Deletion in this
# script is manifest-scoped and should never surprise anyone — but "should
# never" is not a recovery plan, so keep one.
backup_path() {
  local src="$1" label="$2" dest
  [[ -e "$src" ]] || return 0
  dest="$BACKUP_ROOT/${label}-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$BACKUP_ROOT"
  # A directory reached through a link is copied by content: copying the link
  # alone would leave nothing to restore once its entries are removed.
  local from="$src"
  if [[ -L "$src" && -d "$src" ]]; then mkdir -p "$dest"; from="$src/."; fi
  if cp -a "$from" "$dest" 2>/dev/null; then
    info "🛟 Backup written: $dest"
  else
    warn "Could not back up $src — aborting rather than deleting unbacked data."
    exit 1
  fi
}

# Relative paths of every regular file under a directory, sorted.
list_files_rel() {
  local root="$1"
  [[ -d "$root" ]] || return 0
  ( cd "$root" && find . -type f 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort )
}

# Top-level entry names under a directory, sorted.
list_dirs_rel() {
  local root="$1"
  [[ -d "$root" ]] || return 0
  ( cd "$root" && find . -mindepth 1 -maxdepth 1 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort )
}

# An address without its user part, query and fragment, for messages. The user
# part is cut from the host part only (the text up to the first /, ? or #). An
# @ anywhere after that cannot be placed (a query that holds one, a password
# with a raw / or ?), so the address is then not shown at all.
public_url() {
  local url="$1" scheme="" host rest
  if [[ "$url" == *://* ]]; then scheme="${url%%://*}://"; url="${url#*://}"; fi
  host="${url%%[/?#]*}"; rest="${url#"$host"}"
  if [[ "$rest" == *@* ]]; then printf '<address hidden>'; return 0; fi
  printf '%s%s%s' "$scheme" "${host##*@}" "${rest%%[?#]*}"
}

# True when an address may carry a secret: a password, a query, a fragment, an
# @ after the host part, or any user part outside ssh (an https user is often
# a token). A bare ssh user such as git@host is not one.
url_holds_secret() {
  local url="$1" scheme="" host rest
  if [[ "$url" == *://* ]]; then scheme="${url%%://*}"; url="${url#*://}"; fi
  host="${url%%[/?#]*}"; rest="${url#"$host"}"
  [[ "$rest" != *[@?#]* ]] || return 0
  [[ "$host" == *@* ]] || return 1
  [[ "${host%@*}" != *:* ]] || return 0
  case "$scheme" in ''|ssh|git+ssh) return 1 ;; *) return 0 ;; esac
}

# A folder the caller named with --repo-dir may be a checkout of theirs. It is
# filled when it is missing or empty, and updated when it is a clone of the
# address asked for and can be fast-forwarded. In every other case it is left
# exactly as it is and this run clones into a private directory, so nothing of
# the caller's is deleted and what is deployed is what --repo-url names.
leave_named_cache() {  # what is wrong with it
  warn "$REPO_DIR $1. It is yours and is left as it is; using a private temporary clone for this run."
  PRIVATE_CACHE="$(mktemp -d "${TMPDIR:-/tmp}/noe-cache.XXXXXX")"
  REPO_DIR="$PRIVATE_CACHE/repo"
}

clone_or_update_repo() {
  banner "📦 Grocery Run — Syncing Recipes (git)"
  local shared="" norm
  if norm="$(normal_path "$REPO_DIR")"; then
    # Judge the path as it was given, before any link in it is resolved: a
    # link another account can re-point may lead to a place that looks safe.
    shared="$(controlling_user "$norm")"
    if [[ -z "$shared" ]]; then
      REPO_DIR="$(assert_safe_cache_path "$norm")"
    fi
  else
    shared="UNSAFE:$REPO_DIR"
  fi

  # Root runs git in the cache, and git obeys the config and hooks it finds
  # there. A cache another account can reach (sudo that keeps the caller's
  # HOME) is not used: this run clones into a private directory instead.
  [[ -n "$shared" ]] || shared="$(controlling_user "$REPO_DIR")"
  if [[ -n "$shared" ]]; then
    warn "The repo cache $REPO_DIR is not root's alone (${shared##*:}); using a private temporary clone for this run."
    PRIVATE_CACHE="$(mktemp -d "${TMPDIR:-/tmp}/noe-cache.XXXXXX")"
    REPO_DIR="$PRIVATE_CACHE/repo"
  fi

  # A .git directory can exist yet be unusable — an interrupted clone, a
  # corrupted index, or a tree copied across filesystems. `[[ -d .git ]]` alone
  # is not enough; ask git whether it can actually resolve the repository.
  local need_clone=true named=false came_from
  # Named by the caller, and not already swapped for a private one above.
  if [[ "$REPO_DIR_GIVEN" == true && -z "$PRIVATE_CACHE" ]]; then named=true; fi
  if [[ -d "$REPO_DIR/.git" ]] && git -C "$REPO_DIR" rev-parse --git-dir >/dev/null 2>&1; then
    # A cache keeps the address it was cloned from. Updating it would fetch
    # from there, whatever --repo-url says now.
    came_from="$(git -C "$REPO_DIR" config --get remote.origin.url 2>/dev/null || true)"
    if [[ "$came_from" != "$REPO_URL" ]]; then
      if [[ "$named" == true ]]; then leave_named_cache "was cloned from another address than --repo-url"
      else warn "The cache at $REPO_DIR was cloned from another address — replacing it"; fi
    elif info "🛒 Updating pantry at $REPO_DIR"; git -C "$REPO_DIR" fetch --all --prune >/dev/null 2>&1 \
       && git -C "$REPO_DIR" pull --ff-only >/dev/null 2>&1; then
      need_clone=false
    elif [[ "$named" == true ]]; then
      leave_named_cache "could not be updated (diverged, shallow, or offline)"
    else
      # Diverged branch, shallow clone, detached HEAD, or offline. The script's
      # own cache is disposable, so discard it rather than fail the deploy.
      warn "Update failed (diverged, shallow, or offline) — re-cloning"
    fi
  elif [[ -e "$REPO_DIR" || -L "$REPO_DIR" ]]; then
    if [[ "$named" == true ]] && { [[ ! -d "$REPO_DIR" || -L "$REPO_DIR" ]] || [[ -n "$(ls -A "$REPO_DIR" 2>/dev/null)" ]]; }; then
      leave_named_cache "is not a git clone"
    else
      warn "Cache at $REPO_DIR is not a valid git clone — replacing it"
    fi
  fi

  if [[ "$need_clone" == true ]]; then
    rm -rf "$REPO_DIR"
    mkdir -p "$(dirname "$REPO_DIR")"
    info "🛒 Cloning fresh ingredients into $REPO_DIR"
    local shown cloned=true
    shown="$(public_url "$REPO_URL")"
    if ! url_holds_secret "$REPO_URL"; then
      git clone "$REPO_URL" "$REPO_DIR" || cloned=false
    else
      # git's own messages may repeat parts of the address: not shown.
      git clone "$REPO_URL" "$REPO_DIR" >/dev/null 2>&1 || cloned=false
    fi
    if [[ "$cloned" != true ]]; then
      warn "git clone failed. Check network access and that $shown is reachable."
      exit 1
    fi
  fi
  # What is read from the cache is read from the path that was judged and used.
  AGENTS_SRC="$REPO_DIR/agents"
  SKILLS_SRC="$REPO_DIR/skills"
  success "Pantry stocked"
}

# A manifest is a file in the home being deployed to, so its lines are not
# trusted as paths: an entry may only name something inside the directory it
# belongs to. Anything else is skipped and reported.
safe_rel() {  # a relative path read from a manifest
  case "$1" in
    ''|/*|.|..|./*|../*|*/.|*/..|*/./*|*/../*) return 1;;
  esac
  return 0
}

# True when the parent of base/rel still resolves inside base once links are
# followed, so a linked sub-directory cannot lead a delete somewhere else.
inside_dir() {  # base directory, relative path
  local base parent
  base="$(cd -P -- "$1" 2>/dev/null && pwd)" || return 1
  parent="$(cd -P -- "$(dirname -- "$1/$2")" 2>/dev/null && pwd)" || return 1
  [[ "$parent" == "$base" || "$parent" == "$base"/* ]]
}

managed_agent_path() {  # relative path from the agents manifest
  if safe_rel "$1" && inside_dir "$AGENTS_DST" "$1"; then return 0; fi
  if [[ -n "$1" ]]; then warn "Ignoring manifest entry that is not a file inside $AGENTS_DST: $1"; fi
  return 1
}

# A manifest's lines without carriage returns: the PowerShell deploy writes
# CRLF, and a home may be deployed to by both scripts.
# Only a regular file is read or written: a named pipe planted there would
# hold the run for ever.
manifest_lines() {
  [[ -f "$1" ]] || return 0
  tr -d '\r' < "$1" 2>/dev/null || true
}

write_manifest() {  # file, content
  if [[ -e "$1" && ! -f "$1" ]]; then
    warn "Replacing $1: it is not a regular file"
    rm -f "$1"
  fi
  printf '%s\n' "$2" > "$1"
}

managed_skill_name() {  # name from the skills manifest
  if [[ -n "$1" && "$1" != "." && "$1" != ".." && "$1" != */* ]]; then return 0; fi
  if [[ -n "$1" ]]; then warn "Ignoring manifest entry that is not a skill name: $1"; fi
  return 1
}

# ── Locally edited skills ───────────────────────────────────────────────────
# The fingerprint of a skill folder is the SHA-256 of one "<sha256>  <path>"
# line per file, sorted by path in byte order, each file hashed without its CR
# bytes. scripts/gen-published-skills.sh and deploy_agents.ps1 compute the same.

HASH_TOOL=""       # empty: no fingerprints, so any difference counts as an edit
# Called by main(), after a root run has dropped the PERL* variables: shasum is
# a Perl script, so no hash tool may run before that.
find_hash_tool() {
  if [[ "$(printf '' | sha256sum 2>/dev/null || true)" == e3b0c442* ]]; then HASH_TOOL=sha256sum
  elif [[ "$(printf '' | shasum -a 256 2>/dev/null || true)" == e3b0c442* ]]; then HASH_TOOL=shasum
  elif [[ "$(printf '' | openssl dgst -sha256 2>/dev/null || true)" == *e3b0c442* ]]; then HASH_TOOL=openssl
  fi
}

LOCAL_EDITED=""        # this install's locally edited skills, one name per line
KNOWN_PRINTS=""        # "<fingerprint> <name>" lines that are no local edit
KEPT_SKILLS=()         # skills left as they were, every install of this run
TARGET_BLOCKED=false   # true: this install was not deployed

# The tool's own output, from which the 64 hex digits are taken. No function
# layer in between: each would cost one more process per file.
hash_stdin() {
  case "$HASH_TOOL" in
    sha256sum) exec sha256sum ;;
    shasum)    exec shasum -a 256 ;;
    openssl)   exec openssl dgst -sha256 ;;
  esac
  return 1
}
HEX64='[0-9a-f]{64}'

# Sets PRINT. Fails when the folder has no fingerprint: no tool, something in
# it that is not a file or a folder, a name with a line break, or anything
# unreadable. Callers use it in a condition, where set -e is off: every step is
# checked.
PRINT=""
skill_print() {  # folder
  local odd list f out lines=""
  PRINT=""
  [[ -n "$HASH_TOOL" && -d "$1" && ! -L "$1" ]] || return 1
  odd="$(find "$1" \( \( ! -type f ! -type d \) -o -name $'*\n*' \) 2>/dev/null)" || return 1
  [[ -z "$odd" ]] || return 1
  list="$(set -o pipefail; cd "$1" 2>/dev/null \
    && find . -type f ! -name .DS_Store ! -name Thumbs.db ! -name desktop.ini 2>/dev/null | LC_ALL=C sort)" || return 1
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    f="${f#./}"
    [[ -r "$1/$f" ]] || return 1
    out="$(set -o pipefail; LC_ALL=C tr -d '\r' < "$1/$f" | hash_stdin)" || return 1
    [[ "$out" =~ $HEX64 ]] || return 1
    lines="${lines}${BASH_REMATCH[0]}  ${f}"$'\n'
  done <<< "$list"
  out="$(printf '%s' "$lines" | hash_stdin)" || return 1
  [[ "$out" =~ $HEX64 ]] || return 1
  PRINT="${BASH_REMATCH[0]}"
}

# The well-formed lines of a list of fingerprints. Anything else is ignored.
print_lines() {  # file
  manifest_lines "$1" | LC_ALL=C grep -aE '^[0-9a-f]{64} [A-Za-z0-9._-]+$' || true
}

# 0 when the folder at the destination is a local edit.
skill_is_edited() {  # name
  local src="$SKILLS_SRC/$1" dst="$SKILLS_DST/$1" have
  # diff may open a named pipe and wait on it, so a tree that holds anything
  # but files and folders is never handed to it.
  if [[ -z "$(find "$dst" ! -type f ! -type d 2>/dev/null)" ]] \
     && diff -rq "$src" "$dst" >/dev/null 2>&1; then return 1; fi
  skill_print "$dst" || return 0
  have="$PRINT"
  if skill_print "$src" && [[ "$have" == "$PRINT" ]]; then return 1; fi
  if grep -qxF -- "$have $1" <<<"$KNOWN_PRINTS"; then return 1; fi
  return 0
}

is_local_edit() { grep -qxF -- "$1" <<<"$LOCAL_EDITED"; }

# Reads only. Sets LOCAL_EDITED for the current target.
find_local_edits() {
  LOCAL_EDITED=""
  [[ -d "$SKILLS_SRC" && -d "$SKILLS_DST" ]] || return 0
  local name names
  KNOWN_PRINTS="$(print_lines "$REPO_DIR/scripts/published-skills.txt"; print_lines "$SKILL_PRINTS")"
  names="$(list_dirs_rel "$SKILLS_SRC")"
  while IFS= read -r name; do
    [[ -n "$name" && -d "$SKILLS_SRC/$name" ]] || continue
    # A link, or a file where the folder goes, is dealt with by deploy_skills.
    [[ -d "$SKILLS_DST/$name" && ! -L "$SKILLS_DST/$name" ]] || continue
    if skill_is_edited "$name"; then LOCAL_EDITED="${LOCAL_EDITED}${name}"$'\n'; fi
  done <<< "$names"
}

report_local_edits() {
  local name from="$SKILLS_SRC"
  if [[ -n "$STAGED_SOURCE" ]]; then from="${SHOWN_SOURCE:-<source>/skills}"
  elif [[ -n "$PRIVATE_CACHE" ]]; then from="<a clone of the source>/skills"; fi
  warn "Not deployed: $CLAUDE_DIR holds skills that were edited locally. Nothing in this install was changed."
  if [[ -z "$HASH_TOOL" ]]; then
    warn "No working SHA-256 tool (sha256sum, shasum or openssl) was found, so every skill that differs from the source counts as edited."
  fi
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    warn "Locally edited skill '$name'. To see the difference:"
    printf '      diff -r "%s/%s" "%s/%s"\n' "$from" "$name" "$SKILLS_DST" "$name"
  done <<< "$LOCAL_EDITED"
  info "To keep them as they are and deploy everything else, run again with --keep-local-skills"
  info "To back them up and replace them, run again with --replace-local-skills"
}

# What this deploy installed, so that the next one knows it is no local edit.
# A kept skill keeps the line it had.
write_skill_prints() {  # names of the skills this source ships
  [[ -n "$HASH_TOOL" ]] || return 0
  local name print old lines=""
  old="$(print_lines "$SKILL_PRINTS")"
  while IFS= read -r name; do
    [[ -n "$name" && -d "$SKILLS_SRC/$name" ]] || continue
    if [[ "$KEEP_LOCAL" == true ]] && is_local_edit "$name"; then
      print="$(awk -v n="$name" '$2 == n { print $1; exit }' <<<"$old")"
    else
      skill_print "$SKILLS_SRC/$name" || true
      print="$PRINT"
    fi
    if [[ -n "$print" ]]; then lines="${lines}${print} ${name}"$'\n'; fi
  done <<< "$1"
  # A link is removed as a link, so nothing is written through it.
  if [[ -L "$SKILL_PRINTS" ]]; then rm -f "$SKILL_PRINTS"; fi
  write_manifest "$SKILL_PRINTS" "${lines%$'\n'}"
}

sanitize_target() {
  banner "🧽 Kitchen Cleanup — Sanitizing Workspace (data-safe)"
  mkdir -p "$CLAUDE_DIR"

  if [[ "$FORCE_WIPE" != true ]]; then
    info "Non-destructive deploy: only Nation of Elites content is replaced"
    info "Preserving projects/, settings.json, commands/, plugins/, credentials, and anything you authored"
    success "No destructive cleanup needed"
    return
  fi

  warn "🔄 Force refresh: clearing only content this deploy previously installed"
  info "Preserving projects/ (memory + session history), settings.json, credentials,"
  info "your own agents/skills, and Anthropic's official skills"

  # Agents: drop the managed files, keep everything else. Falling back to the
  # whole tree when no manifest exists would delete user-authored agents, so we
  # deliberately do not — an unmanaged tree is left as it is.
  if [[ -s "$MANIFEST_AGENTS" && -d "$AGENTS_DST" ]]; then
    backup_path "$AGENTS_DST" agents
    while IFS= read -r rel; do
      managed_agent_path "$rel" || continue
      rm -f "$AGENTS_DST/$rel"
    done < <(manifest_lines "$MANIFEST_AGENTS")
    find "$AGENTS_DST" -type d -empty -delete 2>/dev/null || true
  fi

  # Skills: remove only the skill directories this deploy owns.
  if [[ -s "$MANIFEST_SKILLS" && -d "$SKILLS_DST" ]]; then
    backup_path "$SKILLS_DST" skills
    while IFS= read -r name; do
      managed_skill_name "$name" || continue
      # Kept, or backed up and replaced by deploy_skills.
      if is_local_edit "$name"; then continue; fi
      rm -rf "${SKILLS_DST:?}/$name"
    done < <(manifest_lines "$MANIFEST_SKILLS")
  fi

  success "Managed content cleared — user data untouched"
}

deploy_agents() {
  banner "👩‍🍳 Cooking the Agents — Plating to ~/.claude/agents"
  if [[ ! -d "$AGENTS_SRC" ]]; then
    echo "Agents source not found at $AGENTS_SRC" >&2; exit 1
  fi
  local new_list recorded="" rel dst
  new_list="$(list_files_rel "$AGENTS_SRC")"

  # What an earlier deploy installed. With no manifest, nothing here counts as
  # ours: an unrecognised agent is assumed to be yours and is left in place. The
  # manifest is written only after the copy, so a deploy that stops halfway
  # never claims a file it did not install.
  if [[ -f "$MANIFEST_AGENTS" ]]; then
    recorded="$(manifest_lines "$MANIFEST_AGENTS")"
  else
    info "No deploy manifest yet — installing only Nation of Elites files; anything else is left untouched"
  fi

  # Agents retired before manifest tracking existed. Removed unconditionally
  # (with a backup) because leaving them shadows the canonical replacement.
  local -a LEGACY_RETIRED=(
    "07_Orchestrators/Tech_Lead_Orchestrator.md"
  )
  local legacy
  for legacy in "${LEGACY_RETIRED[@]}"; do
    if [[ -f "$AGENTS_DST/$legacy" ]]; then
      backup_path "$AGENTS_DST/$legacy" "agent-retired-$(basename "$legacy")"
      rm -f "$AGENTS_DST/$legacy"
      info "🗑️  Removed retired agent: $legacy"
    fi
  done

  # Purge only files we installed before and the repo no longer ships. Anything
  # you added yourself is not in the manifest, so it is never a deletion target.
  if [[ -d "$AGENTS_DST" && -n "$recorded" ]]; then
    local stale
    stale="$(LC_ALL=C comm -23 <(printf '%s\n' "$recorded" | LC_ALL=C sort) <(printf '%s\n' "$new_list"))"
    if [[ -n "$stale" ]]; then
      backup_path "$AGENTS_DST" agents
      while IFS= read -r rel; do
        managed_agent_path "$rel" || continue
        rm -f "$AGENTS_DST/$rel"
        info "🗑️  Removed stale managed agent: $rel"
      done <<< "$stale"
      find "$AGENTS_DST" -type d -empty -delete 2>/dev/null || true
    fi
  fi

  # A file already at one of our paths that no earlier deploy recorded is
  # someone else's. Keep a copy before replacing it, and report it.
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    dst="$AGENTS_DST/$rel"
    if [[ -L "$dst" ]]; then
      # A link is removed as a link, so nothing is written through it.
      rm -f "$dst"
      FOREIGN_REPLACED="${FOREIGN_REPLACED}agent file $rel, which was a link (the link was replaced; what it pointed to was left as it was)"$'\n'
      continue
    fi
    [[ -e "$dst" ]] || continue
    if [[ -f "$dst" ]]; then
      if grep -qxF -- "$rel" <<<"$recorded"; then continue; fi
      if cmp -s "$AGENTS_SRC/$rel" "$dst"; then continue; fi
    fi
    backup_path "$dst" "agent-replaced-$(basename "$rel")"
    if [[ -d "$dst" ]]; then rm -rf "${dst:?}"; fi   # a directory where the file goes
    FOREIGN_REPLACED="${FOREIGN_REPLACED}agent file $rel, which no earlier deploy installed (your copy is in $BACKUP_ROOT)"$'\n'
  done <<< "$new_list"

  info "Sautéing prompts and garnishing roles → $AGENTS_DST"
  mkdir -p "$AGENTS_DST"
  rsync -a "$AGENTS_SRC/" "$AGENTS_DST/"
  write_manifest "$MANIFEST_AGENTS" "$new_list"
  success "Plated beautifully at $AGENTS_DST"
}

deploy_skills() {
  banner "🎓 Loading Skills Library — Knowledge Transfer"

  # Deploy custom Nation of Elites skills if present
  if [[ -d "$SKILLS_SRC" ]]; then
    local new_skills prev_skills="" name
    new_skills="$(list_dirs_rel "$SKILLS_SRC")"
    [[ -f "$MANIFEST_SKILLS" ]] && prev_skills="$(manifest_lines "$MANIFEST_SKILLS")"

    # Retire skills we shipped previously and no longer do. Scoped to the
    # manifest, so Anthropic's official skills and your own never qualify.
    if [[ -f "$MANIFEST_SKILLS" ]]; then
      local stale_skills
      stale_skills="$(LC_ALL=C comm -23 <(printf '%s\n' "$prev_skills" | LC_ALL=C sort) <(printf '%s\n' "$new_skills"))"
      if [[ -n "$stale_skills" ]]; then
        backup_path "$SKILLS_DST" skills
        while IFS= read -r name; do
          managed_skill_name "$name" || continue
          rm -rf "${SKILLS_DST:?}/$name"
          info "🗑️  Removed retired Nation of Elites skill: $name"
        done <<< "$stale_skills"
      fi
    fi

    # What stands at one of our names. A link or a file is someone else's; a
    # folder was judged by find_local_edits before anything was changed.
    local dst manifest_list=""
    local -a excludes=()
    while IFS= read -r name; do
      [[ -n "$name" && "$name" != */* ]] || continue
      dst="$SKILLS_DST/$name"
      if [[ "$KEEP_LOCAL" == true ]] && is_local_edit "$name"; then
        excludes+=("--exclude=/$name")
        info "Left as it is (edited locally): skill '$name'"
        KEPT_SKILLS+=("skill '$name' in $SKILLS_DST")
        # A run handed over by root reports the name back on this line.
        if [[ -n "$STAGED_SOURCE" ]]; then printf 'NOE-KEPT: %s\n' "$name"; fi
        # The manifest claims it only if an earlier deploy did.
        if grep -qxF -- "$name" <<<"$prev_skills"; then manifest_list="${manifest_list}${name}"$'\n'; fi
        continue
      fi
      manifest_list="${manifest_list}${name}"$'\n'
      if [[ -L "$dst" ]]; then
        # A link is removed as a link, so nothing is written through it.
        rm -f "$dst"
        FOREIGN_REPLACED="${FOREIGN_REPLACED}skill '$name', which was a link (the link was replaced; what it pointed to was left as it was)"$'\n'
        continue
      fi
      [[ -e "$dst" ]] || continue
      if [[ -d "$dst" && -d "$SKILLS_SRC/$name" ]] && ! is_local_edit "$name"; then
        # The source's version or one known to be the toolkit's. One that
        # differs goes whole, so that no file of an older version stays.
        if [[ -z "$(find "$dst" ! -type f ! -type d 2>/dev/null)" ]] \
           && ! diff -rq "$SKILLS_SRC/$name" "$dst" >/dev/null 2>&1; then rm -rf "${dst:?}"; fi
        continue
      fi
      backup_path "$dst" "skill-replaced-$name"
      rm -rf "${dst:?}"
      local why="which no earlier deploy installed"
      if grep -qxF -- "$name" <<<"$prev_skills"; then why="which was edited locally"; fi
      FOREIGN_REPLACED="${FOREIGN_REPLACED}skill '$name', $why (your copy is in $BACKUP_ROOT)"$'\n'
    done <<< "$new_skills"

    info "Installing custom Nation of Elites skills → $SKILLS_DST"
    mkdir -p "$SKILLS_DST"
    rsync -a ${excludes[@]+"${excludes[@]}"} "$SKILLS_SRC/" "$SKILLS_DST/"
    write_manifest "$MANIFEST_SKILLS" "${manifest_list%$'\n'}"
    write_skill_prints "$new_skills"
    success "Custom skills installed"
  else
    info "No custom skills found (optional)"
  fi

  # Anthropic's official skills are opt-in. Claude Code, Cowork and the Claude
  # apps already provide them on most setups (built in or as a plugin), so a
  # second copy under ~/.claude/skills lists each one twice.
  if [[ "$WITH_OFFICIAL_SKILLS" != true ]]; then
    info "Official Anthropic skills not installed (default): Claude already provides them on most setups."
    info "To add copies under $SKILLS_DST, re-run with --with-official-skills"
    return 0
  fi

  info "Installing Anthropic's official skills (--with-official-skills)..."
  # A private directory with an unpredictable name: nobody else on the machine
  # can prepare it or change the clone before it is copied.
  local temp_root temp_skills added=0 kept=0 skill cand src
  if ! temp_root="$(mktemp -d "${TMPDIR:-/tmp}/anthropic-skills.XXXXXX")"; then
    warn "Could not create a temporary directory. No official skills were installed."
    return 0
  fi
  temp_skills="$temp_root/repo"
  if git clone --depth 1 "${NOE_OFFICIAL_SKILLS_URL:-https://github.com/anthropics/skills.git}" "$temp_skills" >/dev/null 2>&1; then
    mkdir -p "$SKILLS_DST"
    for skill in pdf docx pptx xlsx mcp-builder webapp-testing skill-creator web-artifacts-builder canvas-design; do
      # Upstream keeps skills under skills/<name>; older layouts are tried too.
      src=""
      for cand in "$temp_skills/skills/$skill" "$temp_skills/document-skills/$skill" "$temp_skills/$skill"; do
        if [[ -f "$cand/SKILL.md" ]]; then src="$cand"; break; fi
      done
      if [[ -z "$src" ]]; then
        warn "Official skill '$skill' not found in the upstream repo — skipped"
      elif [[ -e "$SKILLS_DST/$skill" ]]; then
        kept=$((kept + 1))   # never overwrite a copy that is already there
      else
        cp -r "$src" "$SKILLS_DST/$skill"
        added=$((added + 1))
      fi
    done
    rm -rf "$temp_root"
    if [[ $((added + kept)) -eq 0 ]]; then
      warn "No official skills were installed: the upstream repo layout was not recognised"
    else
      success "Official Anthropic skills: $added installed, $kept already present and left as they were"
    fi
  else
    rm -rf "$temp_root"
    warn "Could not clone Anthropic's skills (network issue?). No official skills were installed."
  fi
}

# ── Overlap check ────────────────────────────────────────────────────────────
# A deploy that copies cleanly can still leave a mess: the same skill listed
# twice, or two things answering to one name. This looks for every overlap that
# can be seen on disk and names what to do about it. It warns; it deletes
# nothing, because none of it is this deploy's to delete.

OUR_SKILL_NAMES=""      # skills this repo ships, one per line
OUR_AGENT_NAMES=""      # agent name: values this repo ships, one per line
FOREIGN_REPLACED=""     # same-named files this run replaced, one per line
OVERLAP_SEEN=""         # plugin|kind|name already reported for this target
PLUGIN_HITS=""          # kind<TAB>name<TAB>message, for the plugin being scanned
AGENT_NOTES=""          # name<TAB>message, another plugin's agents with our names
COLLAPSE_ABOVE=5        # a plugin sharing more names than this gets one line
OVERLAP_COUNT=0         # this target
OVERLAP_TOTAL=0         # every target of this run

note_overlap() { warn "$1"; OVERLAP_COUNT=$((OVERLAP_COUNT + 1)); }

# Once per plugin, kind and name, however many versions or scopes are installed.
note_plugin_overlap() {  # key, message
  if grep -qxF -- "$1" <<<"$OVERLAP_SEEN"; then return 0; fi
  OVERLAP_SEEN="${OVERLAP_SEEN}${1}"$'\n'
  note_overlap "$2"
}

# One shared name of the plugin being scanned, kept until the plugin is done.
plugin_hit() {  # kind, name, message
  if grep -qF -- "$1"$'\t'"$2"$'\t' <<<"$PLUGIN_HITS"; then return 0; fi
  PLUGIN_HITS="${PLUGIN_HITS}${1}"$'\t'"${2}"$'\t'"${3}"$'\n'
}

# A plugin of this toolkit, by the plugin's exact name.
is_toolkit_plugin() {  # plugin name, this repo's plugin name
  [[ -n "$2" && "$1" == "$2" ]] && return 0
  [[ "$1" == noe || "$1" == nation-of-elites ]]
}

# The shared names of one kind, shortened: "a, b, c, d and 12 more".
shared_names() {  # kind
  printf '%s' "$PLUGIN_HITS" | awk -F'\t' -v k="$1" '
    $1 == k { n++; if (n <= 4) s = s (n > 1 ? ", " : "") $2 }
    END { if (n > 4) s = s " and " (n - 4) " more"; printf "%s", s }'
}

# Report what was kept for one plugin: name by name when there are few, in one
# line when there are many, which usually means a second copy of this toolkit.
flush_plugin_hits() {  # label shown, dedupe key, where it applies
  local label="$1" key="$2" where="$3" total parts="" s kind name msg
  flush_agent_notes "$label" "$key"
  [[ -n "$PLUGIN_HITS" ]] || return 0
  total="$(printf '%s' "$PLUGIN_HITS" | grep -c . || true)"
  if [[ "$total" -gt "$COLLAPSE_ABOVE" ]]; then
    s="$(shared_names skill)";   if [[ -n "$s" ]]; then parts="skills: $s"; fi
    s="$(shared_names command)"; if [[ -n "$s" ]]; then parts="${parts:+$parts; }commands: $s"; fi
    s="$(shared_names agent)";   if [[ -n "$s" ]]; then parts="${parts:+$parts; }agents: $s"; fi
    note_plugin_overlap "$key|many|" "Plugin $label shares $total names with this deploy ($parts).$where Each of them is offered twice. That many usually means the plugin is another copy of this toolkit: disable or uninstall it, or stop deploying with this script."
  else
    while IFS=$'\t' read -r kind name msg; do
      [[ -n "$kind" ]] || continue
      note_plugin_overlap "$key|$kind|$name" "$msg"
    done <<< "$PLUGIN_HITS"
  fi
  PLUGIN_HITS=""
  return 0
}

# Another plugin's agent is always addressed with the plugin's prefix, so a
# shared agent name is a note and not an overlap.
flush_agent_notes() {  # label shown, dedupe key
  local label="$1" key="$2" total names="" name msg
  [[ -n "$AGENT_NOTES" ]] || return 0
  total="$(cat <<<"${AGENT_NOTES}${PLUGIN_HITS}" | grep -c . || true)"
  if [[ "$total" -gt "$COLLAPSE_ABOVE" ]]; then
    while IFS=$'\t' read -r name msg; do
      [[ -n "$name" ]] && names="${names:+$names, }$name"
    done <<< "$AGENT_NOTES"
    if ! grep -qxF -- "$key|agents-note|$names" <<<"$OVERLAP_SEEN"; then
      OVERLAP_SEEN="${OVERLAP_SEEN}$key|agents-note|$names"$'\n'
      info "Note: plugin $label also provides agent(s) $names. They are addressed with the plugin prefix, so this is not counted as an overlap."
    fi
  else
    while IFS=$'\t' read -r name msg; do
      [[ -n "$name" ]] || continue
      grep -qxF -- "$key|agent|$name" <<<"$OVERLAP_SEEN" && continue
      OVERLAP_SEEN="${OVERLAP_SEEN}$key|agent|$name"$'\n'
      info "$msg"
    done <<< "$AGENT_NOTES"
  fi
  AGENT_NOTES=""
  return 0
}

# 0 when the file parses as JSON, or when no parser that runs is at hand to
# say. python3 is started with -I so that it imports nothing from the current
# directory or from a user's site-packages: this may run as root.
json_readable() {
  if python3 -I -c '' >/dev/null 2>&1; then
    if python3 -I -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8-sig"))' "$1" >/dev/null 2>&1; then return 0; else return 1; fi
  fi
  if node -e '' >/dev/null 2>&1; then
    if node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8").replace(/^\uFEFF/, ""))' "$1" >/dev/null 2>&1; then return 0; else return 1; fi
  fi
  return 0
}

# First name: value in a Markdown frontmatter, without quotes or a trailing CR.
frontmatter_name() {
  awk '/^name:/ { sub(/^name:[[:space:]]*/, ""); sub(/[[:space:]]+$/, ""); gsub(/^["\047]|["\047]$/, ""); print; exit }' "$1" 2>/dev/null || true
}

# The string value of one "key": "value" token. \\ becomes / so a Windows path
# written by Claude Code still resolves under Git Bash.
json_string_value() {
  sed -E 's/^"[A-Za-z]+"[[:space:]]*:[[:space:]]*"//; s/"$//; s#\\\\#/#g' <<<"$1"
}

# true, false, or nothing when settings.json does not mention the plugin.
plugin_enabled_state() {  # settings.json, plugin@marketplace
  local file="$1" id_re hit=""
  [[ -f "$file" ]] || return 0
  # The id is matched literally and together with its own value, so a
  # settings.json written on one line cannot lend it another plugin's value.
  id_re="$(printf '%s' "$2" | sed 's/[][\\.*^$+?(){}|]/\\&/g')"
  hit="$(grep -Eo "\"${id_re}\"[[:space:]]*:[[:space:]]*(true|false)" "$file" 2>/dev/null | head -n 1 || true)"
  case "$hit" in
    *true) printf 'true';;
    *false) printf 'false';;
  esac
  return 0
}

# Keep every skill, command or agent under one plugin directory that shares a
# name with something this repo ships. flush_plugin_hits reports them.
scan_plugin_dir() {  # directory, label shown, plugin namespace, where it applies, this repo's plugin name
  local root="$1" label="$2" ns="$3" where="$4" own="${5:-}" d f n
  for d in "$root"/skills/*/; do
    [[ -f "${d}SKILL.md" ]] || continue
    n="$(basename "$d")"
    if grep -qxF -- "$n" <<<"$OUR_SKILL_NAMES"; then
      plugin_hit skill "$n" "Skill '$n' is also provided by plugin $label (as $ns:$n).$where Both are listed and either can be picked for the same request: disable the plugin, or remove $SKILLS_DST/$n."
    fi
  done
  for f in "$root"/commands/*.md; do
    [[ -f "$f" ]] || continue
    n="$(basename "$f" .md)"
    if grep -qxF -- "$n" <<<"$OUR_SKILL_NAMES"; then
      plugin_hit command "$n" "Command /$n from plugin $label has the same name as the '$n' skill.$where"
    fi
  done
  for f in "$root"/agents/*.md; do
    [[ -f "$f" ]] || continue
    n="$(frontmatter_name "$f")"
    [[ -n "$n" ]] || n="$(basename "$f" .md)"
    if grep -qxF -- "$n" <<<"$OUR_AGENT_NAMES"; then
      if is_toolkit_plugin "$ns" "$own"; then
        plugin_hit agent "$n" "Agent '$n' is also provided by plugin $label (as $ns:$n).$where Both are offered: name the one you mean, or disable the plugin."
      elif ! grep -qF -- "$n"$'\t' <<<"$AGENT_NOTES"; then
        AGENT_NOTES="${AGENT_NOTES}${n}"$'\t'"Agent '$n' is also provided by plugin $label (as $ns:$n).$where Plugin agents are addressed with the plugin prefix, so this is a note, not an overlap."$'\n'
      fi
    fi
  done
  return 0
}

# One plugin of installed_plugins.json: its state in settings.json, the projects
# it was installed for, and its install directories.
report_plugin() {  # id, state, projects, install paths, this repo's plugin name
  local id="$1" state="$2" projects="$3" paths="$4" own="$5" where="" list p
  [[ -n "$id" ]] || return 0
  if [[ "$state" != "true" ]]; then
    list="$(printf '%s' "$projects" | LC_ALL=C sort -u | awk 'NF { printf "%s%s", (n++ ? "; " : ""), $0 }')"
    if [[ -n "$list" ]]; then
      where=" settings.json here does not enable it; it is installed for: $list."
    else
      where=" settings.json here does not enable it, so this applies only where a project does."
    fi
  fi

  # 1) This repo installed as a plugin as well. Then every skill and both
  #    agents exist twice: once from the plugin, once from this copy.
  if [[ -n "$own" && "${id%%@*}" == "$own" ]]; then
    case "$state" in
      false) info "Plugin $id is installed but disabled in settings.json: no duplicate listing";;
      true)  note_overlap "Plugin $id is enabled AND this script copied the same skills and agents into $CLAUDE_DIR: each one is listed twice. Keep one: run '/plugin uninstall $id', or stop deploying with this script.";;
      *)     note_overlap "Plugin $id is installed AND this script copied the same skills and agents into $CLAUDE_DIR.$where Wherever the plugin is enabled, each one is listed twice. Keep one: run '/plugin uninstall $id' there, or stop deploying with this script.";;
    esac
    return 0
  fi

  # 2) Another installed plugin that ships one of our names. Plugins switched
  #    off in settings.json are skipped.
  [[ "$state" != "false" ]] || return 0
  while IFS= read -r p; do
    [[ -n "$p" && -d "$p" ]] || continue
    scan_plugin_dir "$p" "$id" "${id%%@*}" "$where" "$own"
  done <<< "$paths"
  flush_plugin_hits "$id" "$id" "$where"
  return 0
}

check_overlaps() {
  banner "🧭 Overlap Check — Plugins, Commands, Other Skills"
  OVERLAP_COUNT=0
  local settings="$CLAUDE_DIR/settings.json"
  local installed="$CLAUDE_DIR/plugins/installed_plugins.json"
  local line own="" id="" state="" projects="" paths="" tok p f d n
  OVERLAP_SEEN=""

  # 0) Same-named files this run had to replace.
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    note_overlap "Replaced $line."
  done <<< "$FOREIGN_REPLACED"

  if [[ -f "$REPO_DIR/.claude-plugin/plugin.json" ]]; then
    own="$(grep -m1 '"name"' "$REPO_DIR/.claude-plugin/plugin.json" 2>/dev/null \
            | sed -E 's/.*"name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/' || true)"
  fi

  # installed_plugins.json is read as a stream of tokens in file order: a
  # "plugin@marketplace": [ key, then the projectPath and installPath of each
  # of its installs. That holds whether the file is indented or on one line.
  if [[ -f "$installed" ]]; then
    # A damaged file is recognised by a JSON parser when python3 or node is
    # installed, and otherwise by its shape: the "plugins" key is missing, or
    # the file does not end with a closing brace.
    if ! grep -q '"plugins"' "$installed" 2>/dev/null \
       || [[ "$(tr -d '[:space:]' < "$installed" 2>/dev/null | tail -c 1)" != "}" ]] \
       || ! json_readable "$installed"; then
      note_overlap "Could not read $installed, so installed plugins were NOT checked for overlaps."
    fi
    while IFS= read -r tok; do
      case "$tok" in
        '"installPath"'*) paths="${paths}$(json_string_value "$tok")"$'\n';;
        '"projectPath"'*) projects="${projects}$(json_string_value "$tok")"$'\n';;
        *)
          report_plugin "$id" "$state" "$projects" "$paths" "$own"
          id="${tok#\"}"; id="${id%%\"*}"; projects=""; paths=""
          state="$(plugin_enabled_state "$settings" "$id")"
          ;;
      esac
    done < <(grep -Eo '"[^"]+@[^"]+"[[:space:]]*:[[:space:]]*\[|"(installPath|projectPath)"[[:space:]]*:[[:space:]]*"[^"]*"' "$installed" 2>/dev/null || true)
    report_plugin "$id" "$state" "$projects" "$paths" "$own"
  fi

  # Plugins synced from a Claude account live outside installed_plugins.json.
  for p in "$CLAUDE_DIR"/plugins/synced/*/*/; do
    [[ -d "$p" ]] || continue
    p="${p%/}"
    n="$(basename "$p")"; n="${n%%~*}"
    if [[ -n "$own" && "$n" == "$own" ]]; then
      note_plugin_overlap "synced:$n|self|" "Plugin $n is synced from your Claude account AND this script copied the same skills and agents into $CLAUDE_DIR: each one is listed twice. Keep one."
      continue
    fi
    scan_plugin_dir "$p" "$n (synced from your Claude account)" "$n" "" "$own"
    flush_plugin_hits "$n (synced from your Claude account)" "synced:$n" ""
  done

  # 3) Your own slash commands with a skill's name: /name becomes ambiguous.
  for f in "$CLAUDE_DIR"/commands/*.md; do
    [[ -f "$f" ]] || continue
    n="$(basename "$f" .md)"
    if grep -qxF -- "$n" <<<"$OUR_SKILL_NAMES"; then
      note_overlap "Command $f has the same name as the '$n' skill, so /$n is ambiguous. Rename or remove one."
    fi
  done

  # 4) Another skill directory that declares one of our names.
  for f in "$SKILLS_DST"/*/SKILL.md; do
    [[ -f "$f" ]] || continue
    d="$(basename "$(dirname "$f")")"
    if grep -qxF -- "$d" <<<"$OUR_SKILL_NAMES"; then continue; fi
    n="$(frontmatter_name "$f")"
    if [[ -n "$n" ]] && grep -qxF -- "$n" <<<"$OUR_SKILL_NAMES"; then
      note_overlap "Skill directory $SKILLS_DST/$d declares 'name: $n', the same as this deploy's '$n' skill."
    fi
  done

  if [[ "$OVERLAP_COUNT" -eq 0 ]]; then
    success "No overlaps: nothing else on this install shares a name with what was deployed"
  else
    warn "$OVERLAP_COUNT overlap(s) to review above. Nothing was deleted on their account."
  fi
  OVERLAP_TOTAL=$((OVERLAP_TOTAL + OVERLAP_COUNT))
  # A run handed over by root reports its count back on this line.
  if [[ -n "$STAGED_SOURCE" ]]; then printf 'NOE-OVERLAPS: %s\n' "$OVERLAP_COUNT"; fi
  return 0
}

configure_official_plugins() {
  banner "🔌 Official Plugins — Autoconfiguration"


  # Check if Claude Code is installed
  if ! command -v claude >/dev/null 2>&1; then
    warn "Claude Code CLI not found. Skipping plugin autoconfiguration."
    info "Install Claude Code first, then re-run this script to configure plugins."
    return
  fi

  info "Detecting available official Anthropic plugins..."
  info "These plugins connect your agents to external services via MCP."
  echo ""

  # List of official plugins with descriptions
  # Names below are the actual official plugin ids in claude-plugins-official.
  # Note: Jira AND Confluence ship together in the single "atlassian" plugin.
  local -a PLUGINS=(
    "github:GitHub (issues, PRs, code search, actions)"
    "gitlab:GitLab (issues, MRs, pipelines)"
    "slack:Slack (messaging, channels, notifications)"
    "atlassian:Atlassian — Jira & Confluence (tickets, sprints, wiki)"
    "linear:Linear (issues, projects, cycles)"
    "figma:Figma (design files, components)"
    "sentry:Sentry (error tracking, performance)"
    "vercel:Vercel (deployments, preview URLs)"
    "firebase:Firebase (auth, Firestore, hosting)"
    "supabase:Supabase (Postgres, auth, storage)"
    "notion:Notion (docs, databases, wikis)"
    "asana:Asana (tasks, timelines, portfolios)"
  )

  echo "  Available plugins:"
  for entry in "${PLUGINS[@]}"; do
    local name="${entry%%:*}"
    local desc="${entry#*:}"
    printf "    ${CYAN}%-14s${RESET} %s\n" "$name" "$desc"
  done
  echo ""

  # Non-interactive mode: just inform
  if [[ ! -t 0 ]]; then
    info "Running in non-interactive mode. Install plugins manually with:"
    info "  /plugin install <name>@claude-plugins-official"
    return
  fi

  printf "  Install official plugins interactively? [y/N] "
  read -r answer
  if [[ "$answer" != [yY]* ]]; then
    info "Skipping plugin installation. Install later with: /plugin install <name>@claude-plugins-official"
    return
  fi

  local installed=0
  for entry in "${PLUGINS[@]}"; do
    local name="${entry%%:*}"
    local desc="${entry#*:}"
    printf "    Install ${BOLD}%s${RESET} (%s)? [y/N] " "$name" "$desc"
    read -r ans
    if [[ "$ans" == [yY]* ]]; then
      info "Run in Claude Code: /plugin install ${name}@claude-plugins-official"
      installed=$((installed + 1))
    fi
  done

  if [[ "$installed" -gt 0 ]]; then
    success "$installed plugin(s) selected. Run the /plugin install commands in Claude Code to complete setup."
  else
    info "No plugins selected."
  fi
}

check_semgrep() {
  banner "🔍 Semgrep SAST — Checking Installation"

  # Semgrep is optional. A missing or broken binary must never fail the deploy —
  # the SAST skill ships regardless, and the MCP plugin works independently.
  if command -v semgrep >/dev/null 2>&1; then
    may_run semgrep || return 0
    local sg_version=""
    sg_version=$(semgrep --version 2>/dev/null | grep -m1 '[0-9]' || true)
    if [[ -n "$sg_version" ]]; then
      success "Semgrep installed: v${sg_version}"

      # Check for Semgrep token
      if [[ -f "$HOME/.semgrep/settings.yml" ]]; then
        success "Semgrep token configured (~/.semgrep/settings.yml)"
      else
        warn "Semgrep token not found. Run 'semgrep login' to authenticate for full rule access."
      fi
    else
      # A shim resolves on PATH but the interpreter or package behind it is broken.
      warn "Semgrep found on PATH but not runnable. Reinstall with: pipx install --force semgrep"
      info "Skipping — the Semgrep SAST skill is deployed and unaffected."
    fi
  else
    warn "Semgrep not installed. Install with: pipx install semgrep"
    info "Semgrep SAST skill is deployed but CLI scanning requires the semgrep binary."
    info "The Semgrep MCP plugin (if enabled in Claude Code) works independently."
  fi
}

# ---------------------------------------------------------------------------
# Model-alias preflight. Both checks are advisory: they never fail the
# deploy and never prompt. Results land in these globals for the final summary.
# ---------------------------------------------------------------------------
# The oldest Claude Code on which all three aliases reach the current model
# generation. Newer releases move the aliases to newer models by themselves.
MIN_CLAUDE_VERSION="2.1.354"
CLAUDE_VERSION_STATUS=""       # one-line result for the completion summary
PROVIDER_PIN_STATUS=""
# The release-cycle skill's scope lock runs on node.
MIN_NODE_VERSION="18.0.0"

# version_ge A B -> exit 0 when A >= B. Numeric per component (2.1.1000 > 2.1.284).
# Returns 2 when either side is not a dotted-numeric version.
version_ge() {
  local re='^([0-9]+)\.([0-9]+)\.([0-9]+)'
  local -a a b
  [[ "$1" =~ $re ]] || return 2
  a=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
  [[ "$2" =~ $re ]] || return 2
  b=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
  local i
  for i in 0 1 2; do
    if (( 10#${a[i]} > 10#${b[i]} )); then return 0; fi
    if (( 10#${a[i]} < 10#${b[i]} )); then return 1; fi
  done
  return 0
}

check_claude_version() {
  local raw="" ver=""
  if ! command -v claude >/dev/null 2>&1; then
    info "Claude Code CLI not found on PATH; skipping version check (need >= $MIN_CLAUDE_VERSION for the sonnet/opus/haiku aliases)."
    CLAUDE_VERSION_STATUS="claude CLI not found (version check skipped)"
    return 0
  fi
  if ! may_run claude; then
    CLAUDE_VERSION_STATUS="claude not run (version check skipped)"
    return 0
  fi
  raw="$(claude --version 2>/dev/null </dev/null || true)"
  ver="$(printf '%s' "$raw" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
  if [[ -z "$ver" ]]; then
    info "Could not parse 'claude --version' output; skipping version check."
    CLAUDE_VERSION_STATUS="claude version unparseable (check skipped)"
    return 0
  fi
  if version_ge "$ver" "$MIN_CLAUDE_VERSION"; then
    success "Claude Code $ver is recent enough for the opus/sonnet/haiku aliases (>= $MIN_CLAUDE_VERSION)"
    CLAUDE_VERSION_STATUS="Claude Code $ver OK (>= $MIN_CLAUDE_VERSION)"
  else
    warn "Claude Code $ver is older than $MIN_CLAUDE_VERSION: 'sonnet'/'opus'/'haiku' aliases (agents and per-call model: haiku) will run on older models until you update (run: claude update)"
    CLAUDE_VERSION_STATUS="WARN: Claude Code $ver < $MIN_CLAUDE_VERSION (run: claude update)"
  fi
  return 0
}

# The version is printed only when the whole answer has the expected shape.
check_node_version() {
  local raw="" found="none" re='^v([0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6})(-[^[:cntrl:]]*)?$'
  if command -v node >/dev/null 2>&1; then
    may_run node || return 0
    found="an unreadable version"
    if raw="$(node --version 2>/dev/null </dev/null)" && [[ "$raw" =~ $re ]]; then
      found="v${BASH_REMATCH[1]}"
      if version_ge "${found#v}" "$MIN_NODE_VERSION"; then
        success "Node $found is recent enough for the release-cycle skill's scope lock (>= ${MIN_NODE_VERSION%%.*})"
        return 0
      fi
    fi
  fi
  warn "Node ${MIN_NODE_VERSION%%.*} or later is not on the PATH (found: $found). The release-cycle skill's scope lock needs it there before Claude Code starts: install Node, then restart Claude Code. Everything else in the toolkit works without it."
}

check_provider_pins() {
  local providers="" missing=0
  [[ -n "${CLAUDE_CODE_USE_BEDROCK:-}" ]] && providers+=" Bedrock"
  [[ -n "${CLAUDE_CODE_USE_VERTEX:-}" ]] && providers+=" Vertex"
  [[ -n "${CLAUDE_CODE_USE_FOUNDRY:-}" ]] && providers+=" Foundry"
  if [[ -z "$providers" ]]; then
    PROVIDER_PIN_STATUS="no third-party provider env detected (aliases resolve natively)"
    return 0
  fi
  if [[ -z "${ANTHROPIC_DEFAULT_SONNET_MODEL:-}" ]]; then
    local sonnet_id="claude-sonnet-5-6"
    [[ -n "${CLAUDE_CODE_USE_BEDROCK:-}" ]] && sonnet_id="global.anthropic.claude-sonnet-5-6"
    warn "Third-party provider detected (${providers# }): 'sonnet' stays on an older Sonnet until pinned. Add: export ANTHROPIC_DEFAULT_SONNET_MODEL=$sonnet_id"
    missing=1
  fi
  if [[ -z "${ANTHROPIC_DEFAULT_HAIKU_MODEL:-}" ]]; then
    local haiku_id="claude-haiku-5-5"
    [[ -n "${CLAUDE_CODE_USE_BEDROCK:-}" ]] && haiku_id="anthropic.claude-haiku-5-5"
    warn "Third-party provider detected (${providers# }): 'haiku' (council-of-experts, per-call model: haiku) stays on an older Haiku until pinned. Add: export ANTHROPIC_DEFAULT_HAIKU_MODEL=$haiku_id"
    missing=1
  fi
  if [[ -n "${CLAUDE_CODE_USE_FOUNDRY:-}" && -z "${ANTHROPIC_DEFAULT_OPUS_MODEL:-}" ]]; then
    warn "Foundry detected: 'opus' stays on Opus 4.6 until pinned. Add: export ANTHROPIC_DEFAULT_OPUS_MODEL=claude-opus-5-6"
    missing=1
  fi
  if [[ "$missing" -eq 1 ]]; then
    PROVIDER_PIN_STATUS="WARN: provider (${providers# }) missing model pin(s); see warnings above"
  else
    PROVIDER_PIN_STATUS="provider (${providers# }) model pins set"
  fi
  return 0
}

validate_install() {
  local missing=0
  banner "🧪 Taste Test — Freshness & Sanity Checks"

  # 1) Both gate agents present. v5.0.0 retired the role roster; these two are
  #    the only agents the repo ships, flat under agents/.
  local _gate
  for _gate in code-reviewer cyber-sentinel; do
    if [[ -f "$AGENTS_DST/$_gate.md" ]]; then
      success "Gate agent present: $_gate"
    else
      echo "Missing gate agent at $AGENTS_DST/$_gate.md" >&2
      missing=1
    fi
  done

  # 2) Retired roster left behind. The purge is manifest-scoped, so role files
  #    from an install that predates manifests, or copied in by hand, are not
  #    ours to delete. Warn only: someone may have kept a role on purpose.
  #    Every v4 division directory was named NN_Something.
  local -a _leftover=()
  local _d
  while IFS= read -r _d; do
    [[ -n "$_d" ]] && _leftover+=("$(basename "$_d")")
  done < <(find "$AGENTS_DST" -mindepth 1 -maxdepth 1 -type d -name '[0-9][0-9]_*' 2>/dev/null || true)
  if [[ ${#_leftover[@]} -gt 0 ]]; then
    warn "Found pre-v5 role directories under $AGENTS_DST: ${_leftover[*]}"
    warn "This deploy did not install them, so it left them alone. Remove them by hand unless you kept them on purpose (see MIGRATION_GUIDE.md)."
  else
    success "No stale leftovers: retired role roster not found"
  fi

  # 2b) One definition per gate. A leftover v4 Code_Reviewer.md or
  #     Cyber_Sentinel.md declares the same name: as the new file, and Claude
  #     Code may load the old one. That is a broken install, so it fails.
  local _defs _ndefs
  for _gate in code-reviewer cyber-sentinel; do
    _defs="$(find -H "$AGENTS_DST" -type f -exec grep -lE "^name:[[:space:]]*${_gate}[[:space:]]*$" {} + 2>/dev/null || true)"
    _ndefs=0
    [[ -n "$_defs" ]] && _ndefs="$(printf '%s\n' "$_defs" | wc -l | tr -d ' ')"
    if [[ "$_ndefs" -gt 1 ]]; then
      warn "More than one file defines '$_gate'; Claude Code may load the old one. Keep $AGENTS_DST/$_gate.md and remove the rest:"
      printf '%s\n' "$_defs" | sed 's/^/      /' >&2
      missing=1
    fi
  done

  # 3) Count sanity. The repo ships 2; anything above that is yours.
  local count
  count=$({ find -H "$AGENTS_DST" -type f -exec grep "^name:[[:space:]]" {} + 2>/dev/null || true; } | wc -l | tr -d ' ')
  if [[ "$count" -ge 2 ]]; then
    success "Agent definitions installed: $count (2 shipped by Nation of Elites)"
  else
    warn "Fewer than 2 agent definitions found: $count (verify deployment)"
  fi

  # 4) Check skills installation
  if [[ -d "$SKILLS_DST" ]]; then
    local skills_count
    skills_count=$(find "$SKILLS_DST" -name "SKILL.md" | wc -l | tr -d ' ')
    if [[ "$skills_count" -ge 3 ]]; then
      success "Skills library detected: $skills_count skills available"
    else
      warn "Few skills detected: $skills_count (installation may be incomplete)"
    fi
  else
    info "No skills directory found (optional feature)"
  fi

  # 5) Verify Semgrep SAST skill deployed
  if [[ -f "$SKILLS_DST/semgrep-sast/SKILL.md" ]]; then
    success "Semgrep SAST skill deployed"
  else
    warn "Semgrep SAST skill not found at $SKILLS_DST/semgrep-sast/SKILL.md"
  fi

  # 6) Verify pipeline skills deployed. v4.0.0 consolidated five pipeline
  #    skills into the three listed below; probing for any other name warns
  #    on a correct deployment.
  local _missing_pipeline=()
  local _s
  for _s in pipeline-quality pipeline-full-build-cloud pipeline-full-build-desktop; do
    [[ -f "$SKILLS_DST/$_s/SKILL.md" ]] || _missing_pipeline+=("$_s")
  done
  if [[ ${#_missing_pipeline[@]} -eq 0 ]]; then
    success "Pipeline skills deployed (quality + cloud + desktop)"
  else
    warn "Pipeline skills not fully deployed - missing: ${_missing_pipeline[*]}"
  fi

  # 7) Print WSL2 path hint
  if grep -qi microsoft /proc/version 2>/dev/null; then
    info "WSL2 detected. Peek into the dining room via Windows Explorer: \\wsl.localhost\\Ubuntu\\home\\${USER:-$(id -un)}\\.claude"
  fi

  if [[ "$missing" -ne 0 ]]; then
    exit 2
  fi
  success "Taste test passed — everything's delicious"
}

# ── Retired v4 agents still named in a CLAUDE.md ────────────────────────────
# A warning only: the files are the user's and are never changed.
own_plugin_name() {
  local size
  [[ -f "$1" ]] || return 0
  # Root opens it only when it is root's alone.
  [[ -z "$(controlling_user "$1")" ]] || return 0
  size="$(wc -c 2>/dev/null < "$1" | tr -d ' ' || true)"
  [[ "$size" =~ ^[0-9]+$ ]] && [[ "$size" -le 65536 ]] || return 0
  grep -m1 '"name"' "$1" 2>/dev/null | sed -E 's/.*"name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/' || true
}

is_toolkit_checkout() {  # directory, or one above it, is this toolkit's repo
  local dir="$1" own
  own="$(own_plugin_name "$REPO_DIR/.claude-plugin/plugin.json")"
  while [[ -n "$dir" && "$dir" != "/" && "$dir" != "." ]]; do
    if [[ -n "$own" && "$(own_plugin_name "$dir/.claude-plugin/plugin.json")" == "$own" ]]; then return 0; fi
    dir="$(dirname "$dir")"
  done
  return 1
}

# The names of the agent files under a directory, one per line. File names
# only; nothing is opened.
agent_file_names() {  # directory
  [[ -d "$1" && -z "$(controlling_user "$1")" ]] || return 0
  find -H "$1" -type f -name '*.md' 2>/dev/null | sed 's|.*/||; s|\.md$||' || true
}

check_claude_md() {  # path of a CLAUDE.md, names of the agents that do exist
  local file="$1" have="${2:-}" list="$REPO_DIR/scripts/retired-agents.txt" size found
  [[ -f "$list" && -f "$file" ]] || return 0
  # Root reads only what is root's alone; the rest is read by its owner.
  [[ -z "$(controlling_user "$file")" ]] || return 0
  size="$(wc -c 2>/dev/null < "$file" | tr -d ' ' || true)"
  [[ "$size" =~ ^[0-9]+$ ]] && [[ "$size" -le 1048576 ]] || return 0
  # A name counts as a whole word, as listed or as v4 wrote it in name:
  # (lower case, hyphens).
  # A retired name the user has an agent file for is theirs, and is left out.
  # @agent-<name> is the same name.
  found="$(NOE_HAVE="$have" LC_ALL=C awk '
    BEGIN { m = split(ENVIRON["NOE_HAVE"], h, "\n"); for (i = 1; i <= m; i++) { a = tolower(h[i]); gsub(/_/, "-", a); own[a] = 1 } }
    NR == FNR { sub(/\r$/, ""); if ($0 != "" && $0 !~ /^#/) { a = tolower($0); gsub(/_/, "-", a); want[$0] = a; want[a] = a }; next }
    { gsub(/@agent-/, " "); gsub(/[^A-Za-z0-9_-]+/, " "); for (i = 1; i <= NF; i++) if (($i in want) && !(want[$i] in own) && !(want[$i] in seen)) { seen[want[$i]] = 1; if (++n <= 5) s = s (n > 1 ? ", " : "") $i } }
    END { if (n) printf "%d retired v4 agent name(s): %s%s", n, s, (n > 5 ? " and " (n - 5) " more" : "") }
  ' "$list" "$file" 2>/dev/null || true)"
  if [[ -n "$found" ]]; then
    warn "$file names $found. Those agents no longer exist; see MIGRATION_GUIDE.md. The file was not changed."
  fi
  return 0
}

check_retired_names() {
  # The CLAUDE.md of where the deploy was started from, for the invoking
  # user's own install only. A handed-over run is told that directory.
  local dir="" have
  if [[ -n "$STAGED_SOURCE" ]]; then
    dir="$PROJECT_DIR_ARG"
  elif [[ "$(uid_of "$CLAUDE_DIR")" == "$(id -u)" ]] \
       && [[ "$(id -u)" -ne 0 || -z "${SUDO_USER:-}" || "${SUDO_USER:-}" == root ]]; then
    dir="$START_DIR"
  fi
  if [[ -n "$dir" ]]; then
    if [[ ! -d "$dir" || "$dir" -ef "$CLAUDE_DIR" ]] || is_toolkit_checkout "$dir"; then dir=""; fi
  fi
  have="$(agent_file_names "$AGENTS_DST")"
  if [[ -n "$dir" ]]; then have="$have"$'\n'"$(agent_file_names "${dir%/}/.claude/agents")"; fi
  check_claude_md "$CLAUDE_DIR/CLAUDE.md" "$have"
  if [[ -n "$dir" ]]; then check_claude_md "${dir%/}/CLAUDE.md" "$have"; fi
}

# Everything that writes to one install. Called once per target.
deploy_to_target() {
  set_target_paths "$1"
  banner "🎯 Target: $CLAUDE_DIR"
  FOREIGN_REPLACED=""
  OUR_SKILL_NAMES="$(list_dirs_rel "$SKILLS_SRC")"
  OUR_AGENT_NAMES="$(find "$AGENTS_SRC" -type f -name '*.md' 2>/dev/null | while IFS= read -r f; do frontmatter_name "$f"; done)"
  # Before anything in this install is changed.
  TARGET_BLOCKED=false
  find_local_edits
  if [[ -n "$LOCAL_EDITED" && "$KEEP_LOCAL" != true && "$REPLACE_LOCAL" != true ]]; then
    report_local_edits
    TARGET_BLOCKED=true
    return 0
  fi
  sanitize_target
  deploy_agents
  deploy_skills
  check_overlaps
  validate_install
  check_retired_names
}

# Which installs get written to, given the flags and the environment.
select_targets() {
  if [[ "$ALL_HOMES" != true && ${#CLAUDE_DIR_ARGS[@]} -gt 0 ]]; then
    local dir
    for dir in "${CLAUDE_DIR_ARGS[@]}"; do dir="${dir%/}"; printf '%s\n' "${dir:-/}"; done | awk '!seen[$0]++'
    return 0
  fi
  if [[ "$ALL_HOMES" == true ]]; then
    local found=0
    while IFS= read -r d; do
      is_real_install "$d" && { printf '%s\n' "$d"; found=1; }
    done < <(discover_claude_homes)
    if [[ "$found" -eq 0 ]]; then
      warn "--all-homes found no existing Claude installs; falling back to $(resolve_claude_dir)" >&2
      printf '%s\n' "$(resolve_claude_dir)"
    fi
  else
    printf '%s\n' "$(resolve_claude_dir)"
  fi
}

# An absolute path with the links resolved in the part of it that exists.
physical_path() {
  local path="$1" rest=""
  [[ "$path" == /* ]] || path="$PWD/$path"
  while [[ ! -d "$path" && "$path" != "/" ]]; do
    rest="/$(basename "$path")$rest"
    path="$(dirname "$path")"
  done
  path="$(cd -P -- "$path" 2>/dev/null && pwd)" || return 0
  printf '%s%s' "${path%/}" "$rest"
}

# Every path met while the links in an absolute path are resolved one at a
# time, the path itself first, so that a link in the middle of a chain is seen
# too. Prints LOOP after 40 links.
paths_through_links() {
  local path="$1" hops=0 prefix rest comp link
  while [[ "$hops" -lt 40 ]]; do
    printf '%s\n' "$path"
    prefix=""; rest="${path#/}"; link=""
    while [[ -n "$rest" ]]; do
      comp="${rest%%/*}"
      if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
      if [[ -z "$comp" ]]; then continue; fi
      prefix="$prefix/$comp"
      if [[ -L "$prefix" ]]; then
        # Kept whole, trailing newlines too, so that they can be refused.
        link="$(readlink "$prefix" || true; printf x)"; link="${link%x}"; link="${link%$'\n'}"
        if has_ctrl "$link"; then printf 'LOOP\n'; return 0; fi
        break
      fi
    done
    if [[ -z "$link" ]]; then return 0; fi
    if [[ "$link" != /* ]]; then link="$(dirname "$prefix")/$link"; fi
    path="$link${rest:+/$rest}"
    hops=$((hops + 1))
  done
  printf 'LOOP\n'
}

# 0 when a POSIX or macOS ACL lets someone other than root write to a
# directory, or when there is an ACL that cannot be read.
HAVE_GETFACL=false
if command -v getfacl >/dev/null 2>&1; then HAVE_GETFACL=true; fi
acl_grants_write() {  # path, uid that may write besides root
  local dir="$1" own="${2:-0}" ownname="" mode flagged=0 out entries writes others
  if [[ "$own" != 0 ]]; then ownname="$(name_of_uid "$own")"; fi
  mode="$(LC_ALL=C ls -ld "$dir" 2>/dev/null || true)"; mode="${mode%% *}"
  [[ -n "$mode" ]] || return 0   # not readable: counted as a grant
  [[ "$mode" == *+ ]] && flagged=1
  if [[ "$HAVE_GETFACL" == true ]]; then
    if out="$(LC_ALL=C getfacl -n "$dir" 2>/dev/null)"; then
      # POSIX entries. A default: entry counts too: it is handed on to what a
      # deploy creates there. Anything not understood counts as a grant.
      if printf '%s\n' "$out" | awk -v flagged="$flagged" -v own="$own" -v ownname="${ownname:-root}" '
        /^[[:space:]]*(#|$)/ { next }
        {
          line = $0; eff = ""
          if (match(line, /#effective:[rwxX-]+/)) eff = substr(line, RSTART + 11, RLENGTH - 11)
          sub(/[[:space:]]*#.*$/, "", line)
          if (line !~ /^(default:)?(user|group|mask|other):([^:]*:)?[rwxX-][rwxX-][rwxX-]$/) { bad = 1; next }
          def = sub(/^default:/, "", line)
          n = split(line, f, ":"); type = f[1]; who = (n == 3 ? f[2] : ""); perms = (eff != "" ? eff : f[n])
          if (def || type == "mask") extended = 1
          if (type == "mask" || perms !~ /w/) next
          if (type == "other") bad = 1
          else if (who != "" && who != "0" && who != "root" && !(type == "user" && (who == own || who == ownname))) bad = 1
          else if (who == "" && def && type == "group") bad = 1
        }
        END { exit (bad || (flagged && !extended)) ? 1 : 0 }'; then return 1; fi
      return 0
    fi
    [[ "$flagged" -eq 1 ]]; return
  fi
  # macOS lists the entries with ls -e, and shows @ rather than + for a
  # directory that also has extended attributes.
  [[ "$flagged" -eq 1 || "$mode" == *@ || "$OSTYPE" == darwin* ]] || return 1
  if ! out="$(LC_ALL=C ls -lde "$dir" 2>/dev/null)"; then
    if [[ "$OSTYPE" != darwin* && "$flagged" -eq 0 ]]; then return 1; fi
    return 0
  fi
  # One step at a time: in a pipeline, a reader that stops early can end the
  # writers with a signal and turn a grant into "none".
  entries="$(grep -E '^ *[0-9]+: ' <<<"$out" || true)"
  if [[ -n "$entries" ]]; then
    writes="$(grep -E ' allow .*(add_file|add_subdirectory|delete|write|append|chown)' <<<"$entries" || true)"
    [[ -n "$writes" ]] || return 1
    others="$(grep -vE "^ *[0-9]+: user:(root|${ownname:-root}) " <<<"$writes" || true)"
    [[ -n "$others" ]]; return
  fi
  [[ "$flagged" -eq 1 ]]
}

# A group that is one account's own: its primary group, of the same name, with
# nobody else listed in it and no other account that has it as primary group.
# Whatever cannot be looked up counts as shared.
private_group() {  # uid, gid
  local name line members accounts others
  name="$(name_of_uid "$1")"
  [[ -n "$name" && "$(id -g "$name" 2>/dev/null || true)" == "$2" && "$(id -gn "$name" 2>/dev/null || true)" == "$name" ]] || return 1
  line="$(getent group "$2" 2>/dev/null || true)"
  [[ -n "$line" ]] || line="$(awk -F: -v gid="$2" '$3 == gid { print; exit }' /etc/group 2>/dev/null || true)"
  [[ -n "$line" ]] || return 1
  members="$(cut -d: -f4 <<<"$line")"
  [[ -z "$members" || "$members" == "$name" ]] || return 1
  if command -v getent >/dev/null 2>&1; then
    accounts="$(getent passwd 2>/dev/null)" || return 1
  elif command -v dscl >/dev/null 2>&1; then
    accounts="$(dscl . -list /Users PrimaryGroupID 2>/dev/null)" || return 1
    accounts="$(awk '{ print $1 ":x:-:" $NF }' <<<"$accounts")"
  elif [[ "$OSTYPE" != darwin* && -r /etc/passwd ]]; then
    accounts="$(cat /etc/passwd)" || return 1
  else
    return 1
  fi
  [[ -n "$accounts" ]] || return 1
  others="$(awk -F: -v gid="$2" -v name="$name" -v uid="$1" '$4 == gid && $1 != name && $3 != uid { print $1 }' <<<"$accounts")" || return 1
  [[ -z "$others" ]]
}

# May someone other than root and the owner write to this file or directory
# (for a directory: create or remove names in it)? A helper that fails counts
# as yes. No find -gid: BusyBox has none.
open_to_others() {  # path, its owner's uid
  local dir="$1" uid="$2" found gid
  # One look for the usual case: nobody but the owner may write by mode.
  found="$(find "$dir" -maxdepth 0 \( -perm -0002 -o -perm -0020 \) 2>/dev/null)" || return 0
  if [[ -n "$found" ]]; then
    found="$(find "$dir" -maxdepth 0 -perm -0002 2>/dev/null)" || return 0
    [[ -z "$found" ]] || return 0
    gid="$(gid_of "$dir")"
    [[ "$gid" =~ ^[0-9]+$ ]] || return 0
    if [[ "$gid" != 0 ]]; then
      if [[ "$uid" == 0 ]] || ! private_group "$uid" "$gid"; then return 0; fi
    fi
  fi
  acl_grants_write "$dir" "$uid"
}

# Who, other than root, owns something on an absolute path, from the path
# itself up to /: the first such component, printed as <uid>:<gid>:<dir>. The
# owner is read once, here, so that a later swap of that directory cannot
# change who the deploy runs as. UNSAFE:<dir> when more than that one account
# decides what is there: UNSAFE:two:<dir> for a second owner, UNSAFE:<path> for
# a file, or a directory not sticky like /tmp, that others may write to (by
# mode bits or by an ACL).
foreign_component() {
  local dir="$1" uid owner="" first=""
  while [[ -n "$dir" && "$dir" != "/" && "$dir" != "." ]]; do
    if [[ -e "$dir" || -L "$dir" ]]; then
      uid="$(uid_of "$dir")"
      if [[ -z "$uid" ]]; then printf 'UNSAFE:%s' "$dir"; return 0; fi
      if [[ "$uid" != 0 ]]; then
        if [[ -z "$owner" ]]; then owner="$uid"; first="$uid:$(gid_of "$dir"):$dir"
        elif [[ "$uid" != "$owner" ]]; then printf 'UNSAFE:two:%s' "$dir"; return 0; fi
      fi
      if [[ ! -L "$dir" ]] && [[ -f "$dir" || ( -d "$dir" && ! -k "$dir" ) ]] && open_to_others "$dir" "$uid"; then
        printf 'UNSAFE:%s' "$dir"; return 0
      fi
    fi
    dir="$(dirname "$dir")"
  done
  printf '%s' "$first"
}

# 0 when a .. in an absolute path comes after a part that does not exist.
dotdot_after_missing() {
  local rest="${1#/}" prefix="" comp
  while [[ -n "$rest" ]]; do
    comp="${rest%%/*}"
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
    if [[ "$comp" == .. && ! -d "${prefix:-/}" ]]; then return 0; fi
    prefix="$prefix/$comp"
  done
  return 1
}

# The absolute path without . and .., which is what root judges and then uses.
# A .. is taken only after a directory that exists, with its links followed.
# Fails for a .. after a missing part, or one behind another account's link:
# what it leads to is then not for this run to say. Unchanged unless root.
normal_path() {
  local path="$1" rest out="" comp real
  if [[ "$(id -u)" -ne 0 ]]; then printf '%s' "$path"; return 0; fi
  [[ "$path" == /* ]] || path="$PWD/$path"
  rest="${path#/}"
  while [[ -n "$rest" ]]; do
    comp="${rest%%/*}"
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
    case "$comp" in
      ''|.) ;;
      ..)
        if [[ -z "$out" ]]; then continue; fi
        [[ -d "$out" ]] || return 1
        real="$(cd -P -- "$out" 2>/dev/null && pwd -P)" || return 1
        if [[ "$real" != "$out" && -n "$(controlling_user "$out")" ]]; then return 1; fi
        out="${real%/*}";;
      *) out="$out/$comp";;
    esac
  done
  if has_ctrl "$out"; then return 1; fi
  printf '%s' "${out:-/}"
}

# Who, other than root, decides what is at a path. Nothing unless this run is
# root. Whoever owns a directory on the way can swap what is below it, so both
# the path as typed and the path with its links resolved are walked, and so
# are the places inside an install that the deploy writes to. Where the path,
# or the nearest part of it that exists, is open to other accounts, even with
# the sticky bit, they can put something there before root does: UNSAFE.
# "temp" leaves that last rule out, for a directory used only with mktemp.
controlling_user() {  # path [temp] → what foreign_component prints, or nothing
  [[ "$(id -u)" -eq 0 ]] || return 0
  local abs="$1" kind="${2:-}" path hit sub first="" last=""
  [[ "$abs" == /* ]] || abs="$PWD/$abs"
  if has_ctrl "$abs"; then printf 'UNSAFE:a path with a control character'; return 0; fi
  while IFS= read -r path; do
    if [[ "$path" == LOOP ]] || dotdot_after_missing "$path"; then printf 'UNSAFE:%s' "$abs"; return 0; fi
    last="$path"
    hit="$(foreign_component "$path")"
    case "$hit" in
      '') ;;
      UNSAFE:*) printf '%s' "$hit"; return 0;;
      *)
        if [[ -z "$first" ]]; then first="$hit"
        elif [[ "${hit%%:*}" != "${first%%:*}" ]]; then printf 'UNSAFE:two:%s' "$path"; return 0; fi;;
    esac
  done < <(paths_through_links "$abs")
  if [[ -n "$first" ]]; then printf '%s' "$first"; return 0; fi
  # The install is root's. A place inside it that is not cannot be handed
  # over, and root does not write through it: printed as INSIDE:<place>.
  for sub in agents skills backups; do
    [[ -e "$abs/$sub" || -L "$abs/$sub" ]] || continue
    while IFS= read -r path; do
      if [[ "$path" == LOOP || -n "$(foreign_component "$path")" ]]; then printf 'INSIDE:%s' "$abs/$sub"; return 0; fi
    done < <(paths_through_links "$abs/$sub")
  done
  [[ "$kind" != temp ]] || return 0
  while [[ ! -e "$last" && "$last" != "/" ]]; do last="$(dirname "$last")"; done
  if [[ -d "$last" ]] && open_to_others "$last" 0; then printf 'UNSAFE:%s' "$last"; fi
  return 0
}

# 0 when this run may start a program found on PATH: as root, only one that no
# other account can change.
may_run() {  # command name
  local path
  path="$(command -v "$1" 2>/dev/null)" || return 0
  [[ -n "$(controlling_user "$path")" ]] || return 0
  warn "Not running $1: $path is not root's alone."
  return 1
}

DEPLOYED=()     # installs this run deployed to
RUN_FAILURE=0   # exit code for the end of a run in which an install was not deployed
note_failure() { if [[ "$RUN_FAILURE" -eq 0 ]]; then RUN_FAILURE="$1"; fi; }

# Close every descriptor above 2, so none of root's reaches another account.
close_extra_fds() {
  local f fd
  if [[ -e /dev/fd/0 ]]; then
    for f in /dev/fd/*; do
      fd="${f##*/}"
      if [[ "$fd" =~ ^[0-9]+$ ]] && [[ "$fd" -gt 2 ]]; then eval "exec $fd>&-" 2>/dev/null || true; fi
    done
  else
    for ((fd = 3; fd < 1024; fd++)); do eval "exec $fd>&-" 2>/dev/null || true; done
  fi
}

# Remove the C1 controls (U+0080 to U+009F, as UTF-8 writes them), the bidi
# controls (U+202A to U+202E, U+2066 to U+2069) and every byte that is not
# part of valid UTF-8. Without perl, no byte outside ASCII gets through:
# the other tools read such bytes differently from one system to the next.
strip_c1() {
  if perl -e 1 >/dev/null 2>&1; then
    LC_ALL=C perl -C0 -pe 's{ \xc2[\x80-\x9f] | \xe2\x80[\xaa-\xae] | \xe2\x81[\xa6-\xa9] | ( [\x00-\x7f] | \xc2[\xa0-\xbf] | [\xc3-\xdf][\x80-\xbf] | \xe0[\xa0-\xbf][\x80-\xbf]
      | [\xe1-\xec\xee\xef][\x80-\xbf]{2} | \xed[\x80-\x9f][\x80-\xbf] | \xf0[\x90-\xbf][\x80-\xbf]{2}
      | [\xf1-\xf3][\x80-\xbf]{3} | \xf4[\x80-\x8f][\x80-\xbf]{2} ) | .}{defined $1 ? $1 : ""}gsex'
  else
    LC_ALL=C tr '\200-\377' '?'
  fi
}

# The copy for a hand-over. The stage is root's and cannot be listed by others.
# The script in run/ is root's too: the account's primary group may read it,
# and the account cannot change what it runs. It holds the installer only, so
# it does not matter that the group may be shared. The source and the HOME
# belong to the account alone. What root writes there is root's alone, and root
# reads nothing back from the account's parts. All modes are set while the tree
# is still root's, and the change of owner is the last thing root does to it,
# without following links: afterwards the account could swap an entry for a
# link. The stage stays closed (700, from mktemp) until then.
# Called in a condition, where set -e is off: every step is chained.
stage_copy() {  # stage, owner, group name or nothing, gid
  local stage="$1" owner="$2" group="$3" gid="$4"
  mkdir -p "$stage/src/scripts" "$stage/home" "$stage/run" \
    && cp -R "$AGENTS_SRC" "$stage/src/agents" \
    && { [[ ! -d "$SKILLS_SRC" ]] || cp -R "$SKILLS_SRC" "$stage/src/skills"; } \
    && { [[ ! -d "$REPO_DIR/.claude-plugin" ]] || cp -R "$REPO_DIR/.claude-plugin" "$stage/src/.claude-plugin"; } \
    && { [[ ! -f "$REPO_DIR/scripts/retired-agents.txt" ]] || cp "$REPO_DIR/scripts/retired-agents.txt" "$stage/src/scripts/"; } \
    && { [[ ! -f "$REPO_DIR/scripts/published-skills.txt" ]] || cp "$REPO_DIR/scripts/published-skills.txt" "$stage/src/scripts/"; } \
    && cp "$SELF" "$stage/run/deploy_agents.sh" \
    || return 1
  if [[ -z "$group" ]] || ! chgrp "$group" "$stage/run" 2>/dev/null; then group="$gid"; fi
  chgrp "$group" "$stage/run" "$stage/run/deploy_agents.sh" \
    && chmod 750 "$stage/run" \
    && chmod 640 "$stage/run/deploy_agents.sh" \
    && ( umask 077; : > "$stage/out" && : > "$stage/log" && : > "$stage/pid" ) \
    && chmod -R u=rX,go= "$stage/src" \
    && chmod 700 "$stage/home" \
    && chown -R -P "$owner:$group" "$stage/src" "$stage/home" \
    && chmod 711 "$stage"
}

# Deploy one install as the account it belongs to. Root keeps a copy of this
# script that the account can read but not change, gives it a copy of the
# source that is its own and read-only, and starts the deploy as that account:
# clean environment, an empty HOME, the
# current directory at /, no terminal. A failure is recorded and the run goes
# on to the next install.
deploy_as_owner() {  # target, what controlling_user printed for it
  local target="$1" anchor="$2" uid gid name code=0 n="" real
  [[ "$target" == /* ]] || target="$PWD/$target"
  # The account gets the path with its links resolved: it may not be able to
  # walk the path root typed (a link kept in a directory of root's).
  real="$(physical_path "$target")"
  if [[ -n "$real" ]]; then target="$real"; fi

  if [[ "$anchor" == INSIDE:* ]]; then
    banner "🎯 Target: $target"
    warn "Not deployed: ${anchor#INSIDE:} is a link to, or holds, files that are not root's alone, while the install is root's."
    warn "Root does not write through it. Make it a plain directory of root's, or run this script as the account that uses that install."
    note_failure 4; return 0
  fi
  if [[ "$anchor" == UNSAFE:two:* ]]; then
    banner "🎯 Target: $target"
    warn "Not deployed: two accounts other than root control the path at ${anchor#UNSAFE:two:}, so the run cannot belong to either alone."
    warn "Run this script as the account that uses that install."
    note_failure 4; return 0
  fi
  if [[ "$anchor" == UNSAFE:* ]]; then
    banner "🎯 Target: $target"
    warn "Not deployed: accounts other than root can write to ${anchor#UNSAFE:}, so a root run cannot trust what is below it."
    warn "Run this script as the account that uses that install."
    note_failure 4; return 0
  fi

  uid="${anchor%%:*}"; gid="${anchor#*:}"; gid="${gid%%:*}"
  if ! [[ "$uid" =~ ^[0-9]+$ && "$gid" =~ ^[0-9]+$ ]] || [[ "$uid" -eq 0 ]]; then
    banner "🎯 Target: $target"
    warn "Not deployed: the owner of $target could not be read."
    note_failure 4; return 0
  fi
  name="$(name_of_uid "$uid")"
  if [[ -z "$name" || "$(id -u "$name" 2>/dev/null || true)" != "$uid" ]]; then name=""; fi
  # The group the deploy will run with: the account's own, or for a uid with
  # no account the directory's group (never root's).
  if [[ -n "$name" ]]; then gid="$(id -g "$name")"; elif [[ -z "$gid" || "$gid" == 0 ]]; then gid="$uid"; fi
  local who="${name:-uid $uid}"

  local -a runner=()
  if [[ -n "$name" ]] && command -v runuser >/dev/null 2>&1; then runner=(runuser -u "$name" --)
  elif [[ -n "$name" ]] && command -v sudo >/dev/null 2>&1; then runner=(sudo -n -u "$name" --)
  elif setpriv --reuid "$uid" --regid "$gid" --clear-groups true >/dev/null 2>&1; then runner=(setpriv --reuid "$uid" --regid "$gid" --clear-groups --)
  fi
  if [[ ${#runner[@]} -eq 0 || ! -f "$SELF" || ! -s "$SELF" ]]; then
    banner "🎯 Target: $target"
    warn "Not deployed: this run cannot switch to $who, which owns $target (it needs runuser, sudo or setpriv, and the script started from a file)."
    warn "Run this script as that account. In a container: as that uid, for example docker run --user ${uid:-<uid>}."
    note_failure 4; return 0
  fi

  banner "🎯 Target: $target (deployed as $who, its owner)"
  STAGE_DIR="$(mktemp -d /tmp/noe-deploy.XXXXXX)"   # /tmp: the account has to reach it
  local stage="$STAGE_DIR"
  # chown and chgrp get names where there are names: macOS has nobody as
  # 4294967294, which BSD chown refuses as a number.
  local owner_spec="${name:-$uid}" group_spec=""
  if [[ -n "$name" ]]; then group_spec="$(id -gn "$name" 2>/dev/null || true)"; fi
  if ! stage_copy "$stage" "$owner_spec" "$group_spec" "$gid"; then
    cleanup_temp_stage
    warn "Not deployed: the copy that $who would run could not be prepared."
    note_failure 4; return 0
  fi

  local -a args=(--claude-dir "$target" --staged-source "$stage/src")
  if [[ "$FORCE_WIPE" == true ]]; then args+=(--force-wipe); fi
  if [[ "$KEEP_LOCAL" == true ]]; then args+=(--keep-local-skills); fi
  if [[ "$REPLACE_LOCAL" == true ]]; then args+=(--replace-local-skills); fi
  # The staged copy is removed afterwards: messages name the source kept here.
  if [[ -n "$PRIVATE_CACHE" ]]; then args+=(--shown-source "<a clone of the source>/skills")
  else args+=(--shown-source "$SKILLS_SRC"); fi
  # The invoking user's own install: it may look at the project it was run from.
  if [[ -n "${SUDO_USER:-}" && "$(id -u "$SUDO_USER" 2>/dev/null || true)" == "$uid" ]]; then
    args+=(--project-dir "$START_DIR")
  fi
  # Nothing of root's environment reaches the account except these.
  local -a envs=(PATH="$PATH" HOME="$stage/home" USER="${name:-$uid}" LOGNAME="${name:-$uid}" TMPDIR=/tmp TERM=dumb)
  local var rest val secret official="$WITH_OFFICIAL_SKILLS"
  for var in LANG LC_ALL NOE_OFFICIAL_SKILLS_URL http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY; do
    [[ -n "${!var:-}" ]] || continue
    # These values are command-line arguments, which every account can read.
    # A proxy address with a user part, or any address with a query or a
    # fragment, is held back. Of the skills mirror, a user part is let through
    # only as a bare user name in an ssh or scp-like address. A token inside
    # the path of an address cannot be told apart from the path.
    val="${!var}"; secret=false
    case "$var" in
      LANG|LC_ALL) ;;
      NOE_OFFICIAL_SKILLS_URL)
        case "$val" in *[?#]*|http:/[!/]*@*|https:/[!/]*@*|*:///*@*) secret=true;; esac
        rest="${val#*://}"; rest="${rest%%/*}"
        if [[ "$rest" == *@* ]]; then
          # A % could be an encoded : before a password.
          if [[ "${rest%@*}" == *[:%@]* || ( "$val" == *://* && "$val" != ssh://* ) ]]; then secret=true; fi
        fi;;
      *) case "$val" in *[@?#]*) secret=true;; esac;;
    esac
    if [[ "$secret" == true ]]; then
      warn "$var holds a password or token; not passed to the deploy run as $who."
      # Without its mirror that run would fetch from the public source.
      if [[ "$var" == NOE_OFFICIAL_SKILLS_URL && "$official" == true ]]; then
        official=false
        warn "Official skills were not installed for $who."
      fi
      continue
    fi
    envs+=("$var=$val")
  done
  if [[ "$official" == true ]]; then args+=(--with-official-skills); fi
  # A new session, so the account's processes cannot reach root's terminal,
  # and so that all of them can be ended together.
  local -a wrap=()
  local own_group=false
  if setsid --wait true >/dev/null 2>&1; then wrap+=(setsid --wait)
  elif command -v setsid >/dev/null 2>&1; then wrap+=(setsid)
  elif perl -MPOSIX -e 1 >/dev/null 2>&1; then wrap+=(perl -MPOSIX -e 'defined(POSIX::setsid()) or exit 125; exec @ARGV; exit 127' --)
  elif { : </dev/tty; } 2>/dev/null; then
    cleanup_temp_stage
    warn "Not deployed: this run cannot start the deploy for $who away from root's terminal (it needs setsid or perl)."
    warn "Run this script as that account."
    note_failure 4; return 0
  else own_group=true; fi   # no terminal to leave, but still a group of its own

  # Its output goes to a file of root's, so that a process left behind cannot
  # hold the run up by keeping a pipe open. A watchdog limits the run to 30
  # minutes. Test seam: NOE_HANDOFF_LIMIT (seconds), only with NOE_TEST=1.
  local limit=1800 child started timed_out=false cap=4194304 size too_much=false
  if [[ "${NOE_TEST:-}" == 1 && "${NOE_HANDOFF_LIMIT:-}" =~ ^[0-9]+$ ]]; then limit="$NOE_HANDOFF_LIMIT"; fi
  HANDOFF_PIDFILE="$stage/pid"
  if [[ "$own_group" == true ]]; then set -m; fi
  # The environment is emptied while still root, so the first process under
  # the account never holds root's variables.
  ( cd / || exit 1
    close_extra_fds
    exec env -i PATH="$PATH" TERM=dumb ${wrap[@]+"${wrap[@]}"} \
      bash -c 'echo "$$" > "$1" && shift && exec "$@"' noe-handoff "$stage/pid" \
      "${runner[@]}" env -i "${envs[@]}" bash "$stage/run/deploy_agents.sh" "${args[@]}" ) </dev/null >"$stage/out" 2>&1 &
  child=$!
  if [[ "$own_group" == true ]]; then set +m; fi
  started=$SECONDS
  while kill -0 "$child" 2>/dev/null; do
    if (( SECONDS - started >= limit )); then
      timed_out=true
      end_handoff_group
      kill -KILL "$child" 2>/dev/null || true
      break
    fi
    size="$(wc -c 2>/dev/null < "$stage/out" || true)"; size="${size//[^0-9]/}"
    if [[ -n "$size" ]] && (( size > cap )); then
      too_much=true
      end_handoff_group
      kill -KILL "$child" 2>/dev/null || true
      break
    fi
    sleep 0.2 2>/dev/null || sleep 1
  done
  wait "$child" 2>/dev/null || code=$?
  end_handoff_group
  HANDOFF_PIDFILE=""
  if [[ "$timed_out" == true ]]; then
    code=124
    warn "The deploy run as $who reached the time limit of $limit seconds and was ended."
  fi

  # The output is shown without control characters and kept, so that the
  # overlap count can be read from it.
  { head -c "$cap" "$stage/out" || true; } \
    | LC_ALL=C tr -d '\000-\010\013-\037\177' | strip_c1 | tee "$stage/log" | { grep -vE '^NOE-(OVERLAPS|KEPT): ' || true; } || true

  # Said after the output, so that it is not lost in it.
  if [[ "$too_much" == true ]]; then
    code=1
    printf '\n'
    warn "The deploy run as $who wrote more than 4 MB of output and was ended."
  fi

  n="$(grep -Eo '^NOE-OVERLAPS: [0-9]{1,6}$' "$stage/log" 2>/dev/null | tail -n 1 | sed 's/^NOE-OVERLAPS: //' || true)"
  local kept
  while IFS= read -r kept; do
    KEPT_SKILLS+=("skill '$kept' in $target/skills")
  done < <(sed -n 's/^NOE-KEPT: \([A-Za-z0-9._-]\{1,\}\)$/\1/p' "$stage/log" 2>/dev/null || true)
  cleanup_temp_stage
  if [[ -n "$n" ]]; then OVERLAP_TOTAL=$((OVERLAP_TOTAL + 10#$n)); fi
  if [[ "$code" -eq 0 && -z "$n" ]]; then code=1; fi   # it ended without doing the work
  if [[ "$code" -eq 5 ]]; then
    warn "Not deployed: the deploy to $target, run as $who, stopped with exit code 5: it holds locally edited skills (named above)."
    warn "Run again with --keep-local-skills or --replace-local-skills."
    note_failure 5
    return 0
  fi
  if [[ "$code" -ne 0 ]]; then
    warn "Not deployed: the deploy to $target, run as $who, stopped with exit code $code."
    warn "If files there belong to root from an older deploy, hand them back to that account first."
    if [[ "$code" -eq 2 ]]; then note_failure 2; else note_failure 1; fi
    return 0
  fi
  DEPLOYED+=("$target")
  return 0
}

main() {
  local norm
  if [[ "$(id -u)" -eq 0 ]]; then
    # GIT_* variables carried over from another account (sudo -E, su without
    # -) could point root's git at files and programs of that account, and the
    # PERL ones could make root's perl load that account's code. No root run
    # takes them.
    local var dropped="" how="as root"
    [[ -z "${SUDO_USER:-}" ]] || how="through sudo"
    for var in $(compgen -v GIT_ || true) $(compgen -v PERL || true); do
      unset "$var"; dropped="$dropped $var"
    done
    [[ -z "$dropped" ]] || info "Run $how: not using$dropped"
    # Root's temporary files go where no other account can swap them.
    if [[ -n "${TMPDIR:-}" ]]; then
      if norm="$(normal_path "$TMPDIR")" && [[ -d "$norm" && -z "$(controlling_user "$norm" temp)" ]]; then
        export TMPDIR="$norm"
      else
        info "TMPDIR ($TMPDIR) is not root's alone; using /tmp."
        export TMPDIR=/tmp
      fi
    fi
  fi

  find_hash_tool

  # One install, handed over by a root run: the source is already here, and
  # the machine-wide checks belong to the run that handed it over.
  if [[ -n "$STAGED_SOURCE" ]]; then
    if [[ "$(id -u)" -eq 0 ]]; then echo "--staged-source is never run as root" >&2; exit 1; fi
    if [[ ${#CLAUDE_DIR_ARGS[@]} -ne 1 || ! -d "$STAGED_SOURCE/agents" ]]; then
      echo "--staged-source is used by the script itself, with one --claude-dir" >&2; exit 1
    fi
    REPO_DIR="${STAGED_SOURCE%/}"
    AGENTS_SRC="$REPO_DIR/agents"
    SKILLS_SRC="$REPO_DIR/skills"
    # The copy is read-only at its top. Below it, the modes are opened up so
    # that what is installed stays writable by its owner.
    local part
    for part in "$AGENTS_SRC" "$SKILLS_SRC"; do
      if [[ -d "$part" ]]; then chmod -R u=rwX,g=rX,o= "$part"; fi
    done
    deploy_to_target "${CLAUDE_DIR_ARGS[0]}"
    [[ "$TARGET_BLOCKED" != true ]] || exit 5
    exit 0
  fi

  if [[ "$LIST_HOMES" == true ]]; then
    report_homes
    info "Deploy to one:  bash $0 --claude-dir <path>"
    info "Deploy to all:  bash $0 --all-homes"
    exit 0
  fi

  local -a targets=()
  while IFS= read -r t; do [[ -n "$t" ]] && targets+=("$t"); done < <(select_targets)
  if [[ ${#targets[@]} -eq 0 ]]; then echo "No install to deploy to." >&2; exit 1; fi

  # Root with a HOME that another account controls (a sudo that keeps HOME):
  # the installs above were chosen with it, but what root runs from here on
  # (git, semgrep, claude) reads its settings from HOME, and a .gitconfig can
  # name programs to run. They get root's own home instead.
  if [[ "$(id -u)" -eq 0 ]]; then
    if [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
      if norm="$(normal_path "$XDG_CONFIG_HOME")" && [[ -z "$(controlling_user "$norm")" ]]; then
        export XDG_CONFIG_HOME="$norm"
      else
        unset XDG_CONFIG_HOME
      fi
    fi
    if norm="$(normal_path "$HOME")" && [[ -d "$norm" && -z "$(controlling_user "$norm")" ]]; then
      export HOME="$norm"
    else
      warn "HOME ($HOME) is not root's alone; using root's own home for git and the other tools this run starts."
      HOME="$(home_of root)"; export HOME="${HOME:-/root}"
    fi
    # The same for the files git reads its own settings from.
    local cfg
    for cfg in "$HOME/.gitconfig" "$HOME/.config/git/config" ${XDG_CONFIG_HOME:+"$XDG_CONFIG_HOME/git/config"}; do
      if [[ -n "$(controlling_user "$cfg")" ]]; then
        warn "$cfg is not root's alone; git runs without root's global settings."
        export GIT_CONFIG_GLOBAL=/dev/null
        if ! git_has_config_global; then PRIVATE_GIT_HOME="$(mktemp -d "${TMPDIR:-/tmp}/noe-githome.XXXXXX")"; fi
        break
      fi
    done
  fi

  # From here on each target is the path, without . and .., that is judged.
  local i
  for ((i = 0; i < ${#targets[@]}; i++)); do
    if norm="$(normal_path "${targets[i]}")"; then targets[i]="$norm"; fi
  done

  banner "🍳 Mise en Place — Prepping the Kitchen"
  clone_or_update_repo

  # Say plainly where this is going. The failure mode this guards against is a
  # deploy that "succeeded" against an install nobody actually runs.
  info "Deploying to ${#targets[@]} install(s):"
  for t in "${targets[@]}"; do
    printf "    %s%s\n" "$t" "$(is_real_install "$t" || echo '   (new — no Claude history here)')"
  done

  local owner
  for t in "${targets[@]}"; do
    if ! normal_path "$t" >/dev/null; then
      banner "🎯 Target: $t"
      warn "Not deployed: this path has a '..' after a part that does not exist, or behind a link of another account."
      note_failure 4; continue
    fi
    owner="$(controlling_user "$t")"
    if [[ -n "$owner" ]]; then deploy_as_owner "$t" "$owner"; else
      deploy_to_target "$t"
      if [[ "$TARGET_BLOCKED" == true ]]; then note_failure 5; else DEPLOYED+=("$t"); fi
    fi
  done

  # Machine-wide, not per-target.
  check_semgrep
  banner "Model Alias Preflight"
  check_claude_version
  check_node_version
  check_provider_pins
  configure_official_plugins

  if [[ ${#DEPLOYED[@]} -gt 0 ]]; then banner "🍽️ Dinner Is Served — Installation Complete"; else banner "Nothing Was Deployed"; fi
  for t in ${DEPLOYED[@]+"${DEPLOYED[@]}"}; do success "Deployed: $t"; done
  for t in ${KEPT_SKILLS[@]+"${KEPT_SKILLS[@]}"}; do warn "Kept as edited locally: $t"; done
  info "Claude Code version: ${CLAUDE_VERSION_STATUS:-not checked}"
  info "Provider model pins: ${PROVIDER_PIN_STATUS:-not checked}"
  if [[ "$OVERLAP_TOTAL" -eq 0 ]]; then
    info "Overlap check: clean"
  else
    warn "Overlap check: $OVERLAP_TOTAL overlap(s) reported above"
  fi

  # Last, so the summary above is always printed.
  if [[ "$RUN_FAILURE" -ne 0 ]]; then
    echo "Not every install was deployed: see \"Not deployed\" above" >&2
    exit "$RUN_FAILURE"
  fi
  if [[ "$STRICT" == true && "$OVERLAP_TOTAL" -gt 0 ]]; then
    echo "--strict: $OVERLAP_TOTAL overlap(s) found" >&2
    exit 3
  fi
}

main "$@"
