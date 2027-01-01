#!/usr/bin/env node
// Scope lock for the release-cycle skill. It keeps a release on the roadmap items picked at the start.
// It is a guard against drift, not a security boundary: file writes made through Bash are only caught at the next
// commit, push, tag or deploy.
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { appendFileSync, existsSync, lstatSync, readFileSync, readlinkSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, isAbsolute, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const WINDOWS = process.platform === 'win32';
const real = (p) => realpathSync.native(p);
/** Path of `file` below `dir` with forward slashes, or null when it is outside. */
function below(dir, file) {
  const rel = relative(dir, file).replaceAll('\\', '/');
  return rel.startsWith('../') || rel === '..' || isAbsolute(rel) ? null : rel;
}
/** Turns a path typed in a shell into one Node understands: ~, and Git Bash's /c/dir on Windows. */
const shellPath = (p) => (WINDOWS ? p.replace(/^\/([a-z])(?=\/|$)/i, '$1:/') : p).replace(/^~(?=[\\/]|$)|^\$HOME\b|^\$env:USERPROFILE\b/i, () => homedir());
const SELF_DIR = dirname(real(fileURLToPath(import.meta.url)));
const STATE = 'release-scope.json';
const HEARTBEAT = 'release-scope-hook.json';
/** One line for each review agent or review skill that was started. Appended, because several can start in the same moment. */
const REVIEWS = 'release-scope-reviews.log';
const MAX_WIDEN = 3;
/** The first build and two fix rounds, counted in commits: from the start to the result, and again from the result to the close. */
const MAX_ROUNDS = 3;
/** One combined review of an item and one recheck of its fixes. */
const MAX_REVIEWS = 2;
/** Always allowed without a roadmap row: the owner's standing order to add missing audit tools to the gate. */
const STANDING = ['AUDIT-TOOLS'];
const CLOSED_HEADING = /\b(frozen|gated|deferred|archived?|delivered|done|shipped|completed|parked|rejected|unfixed)\b/i;
const CLOSED_STATUS = /^\W*(done|shipped|delivered|completed|closed|frozen|gated|deferred|parked|stopped|rejected|cancell?ed)\b/i;
/** The quality steps each item proves; "gate" is the one the whole cycle proves. */
const STEPS = ['result', 'tests', 'simplify', 'review', 'security', 'mutation'];
/** What waits until the result was shown once. Tests do not: they are part of getting there. */
const AFTER_RESULT = ['simplify', 'review', 'security', 'mutation'];
/**
 * The result a person can see, named when the item is locked. A pass over REFACTOR.md has none to show, a blocked item
 * could not reach it, and an item locked by an older version never named one.
 */
const owesResult = (item) => Boolean(item.result && item.status !== 'blocked' && !item.paths?.includes(MAP));
const resultMissing = (item) => owesResult(item) && !item.steps?.result;
/** Mutation tests take long, so only an item from KNOWN_ISSUES.md or a pass over REFACTOR.md owes them. A run made anyway is kept. */
const owesMutation = (item) => Boolean(item.known || item.paths?.includes(MAP) || item.steps?.mutation);
const stepsOf = (item) => STEPS.filter((step) => (step === 'mutation' ? owesMutation(item) : step !== 'result' || owesResult(item)));
/** Only these block again when a file changes after the proof. */
const STALES = ['review', 'security'];
const NOT_RUN = /^(not\s+run|not\s+applicable|n\/a|na|skipped|deferred|unavailable|none|todo|tbd)(?!\w)/i;

class Refusal extends Error {}
const refuse = (message) => { throw new Refusal(message); };

const git = (cwd, ...args) =>
  execFileSync('git', ['-c', 'core.quotepath=off', ...args], { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 28, env: { ...process.env, LC_ALL: 'C' } }).replace(/\n$/, '');
const lines = (text) => text.split('\n').filter(Boolean);

function repoAt(dir) {
  let at = resolve(dir);
  while (!existsSync(at) && dirname(at) !== at) at = dirname(at);
  try {
    const root = git(at, 'rev-parse', '--show-toplevel');
    return { root: real(root), common: real(resolve(at, git(at, 'rev-parse', '--git-common-dir'))) };
  } catch (e) {
    if (/not a git repository|must be run in a work tree/i.test(e.stderr ?? '')) return null;
    throw e; // for example "dubious ownership": unknown is not the same as "no repo"
  }
}
const statePath = (repo) => join(repo.common, STATE);
const NONE = { phase: 'none', approved: [] };
/** "unlock scope" lasts only for the session it was typed in, so it cannot switch off a later cycle. */
function load(repo, session) {
  if (!existsSync(statePath(repo))) return { ...NONE };
  const state = JSON.parse(readFileSync(statePath(repo), 'utf8'));
  return state.phase === 'unlocked' && state.session !== session ? { ...NONE } : state;
}
function save(repo, state) {
  writeFileSync(`${statePath(repo)}.tmp`, JSON.stringify(state, null, 2));
  renameSync(`${statePath(repo)}.tmp`, statePath(repo));
}

// ---- is the hook really on? ----
const heartbeat = (repo) => { try { return JSON.parse(readFileSync(join(repo.common, HEARTBEAT), 'utf8')); } catch { return {}; } };
/** The hook sees every scope.mjs call just before it runs, so a stale mark means the hook is off. */
function beat(repo, fromSubagent) {
  writeFileSync(join(repo.common, HEARTBEAT), JSON.stringify({ ...heartbeat(repo), [fromSubagent ? 'subagent' : 'main']: Date.now() }));
}
const HOOK_OFF = 'HOOK NOT RUNNING: out-of-scope edits will not be blocked. Tell the owner. Either the skill was not started in this session (the owner types /release-cycle), '
  + 'or node is not on the PATH this Claude Code window started with (install Node 18 or later, then restart Claude Code: a window keeps the PATH it started with). First run this command once more from inside the project: the mark of the hook lasts a minute. Only "audit" protects the scope now.';
/** Each mark is judged alone: one in the future, or one that is no number, neither counts nor hides a good one. */
const hookSilent = (repo) => { const { main, subagent } = heartbeat(repo); return ![main, subagent].some((at) => { const age = Date.now() - at; return age >= 0 && age <= 60_000; }); };
/** Work begins only under a hook that was seen in the last minute. What closes or inspects a cycle stays free, so no cycle is left that cannot be ended. */
const needHook = (repo, what) => { if (hookSilent(repo)) refuse(`${what} ${HOOK_OFF}`); };
const HOOK_UNSEEN = 'The hook was not seen in the last minute. That is normal in a terminal of your own. Inside Claude Code it means that the lock guards nothing: type /release-cycle there.';
function hookState(repo, state) {
  const { subagent = 0 } = heartbeat(repo);
  if (hookSilent(repo)) return process.env.CLAUDECODE ? HOOK_OFF : HOOK_UNSEEN;
  return `Hook running. Subagent edits: ${subagent > Date.parse(state.lockedAt ?? 0) ? 'checked too' : 'not seen by the hook yet, so check their diff with "audit"'}.`;
}

// ---- paths ----
function globToRegExp(glob) {
  let out = '';
  for (let i = 0; i < glob.length; i++) {
    if (glob.startsWith('**/', i)) { out += '(?:.*/)?'; i += 2; }
    else if (glob.startsWith('**', i)) { out += '.*'; i += 1; }
    else if (glob[i] === '*') out += '[^/]*';
    else if (glob[i] === '?') out += '[^/]';
    else out += glob[i].replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${out}$`);
}
const matches = (file, globs) => globs.some((g) => globToRegExp(g).test(file));
/** Where a cycle records what it noticed and did not fix. */
const ISSUES = 'KNOWN_ISSUES.md';
/** Where a cycle records what each part of the code has been through. A long map is split into files under docs/refactor/. */
const MAP = 'REFACTOR.md';
/** Always in scope, so that they can be written under any lock. */
const BOOKS = [ISSUES, MAP, 'docs/refactor/*.md'];
const allowedGlobs = (state) => [...BOOKS, ...(state.roadmaps ?? []), ...(state.shared ?? []), ...(state.items ?? []).flatMap((i) => i.paths ?? [])];
/** What may be edited now: a finished item's files close when the next one starts, and open again for the gate once every item is closed. */
function editableGlobs(state) {
  const active = state.items.find((i) => i.status === 'active');
  const open = active ? [active] : stillOpen(state).length ? [] : state.items;
  return [...BOOKS, ...(state.roadmaps ?? []), ...(state.shared ?? []), ...open.flatMap((i) => i.paths ?? [])];
}
/** The blob id of a file at the repo root in a commit, when it is a regular file there; otherwise ''. */
function blobAt(repo, rev, file) {
  let row = '';
  try { row = git(repo.root, 'ls-tree', rev, '--', file); } catch { return ''; }
  const [mode = '', type, id] = row.split(/\s+/);
  return type === 'blob' && mode.startsWith('100') ? id : '';
}
const isDirty = (repo, file) => git(repo.root, 'status', '--porcelain', '--', file) !== '';
/** Why a file does not yet hold this cycle's record, or '' when it does: a regular file, committed, with new content. */
function recordGap(repo, state, file, hint, closed = []) {
  const now = blobAt(repo, 'HEAD', file);
  if (!now) return `${file} is not a committed regular file at the repo root (create it if it is missing; if git ignores it, add it with: git add -f ${file})`;
  if (isDirty(repo, file)) return `${file} has changes that are not committed`;
  if (now === blobAt(repo, state.base, file)) return `${file} has the same content as when the scope was locked (${hint})`;
  const since = closed.filter((i) => i.mapAt === now).map((i) => i.id);
  if (since.length) return `${file} has not changed since ${since.join(', ')} was closed (${hint})`;
  return '';
}

function checkGlobs(repo, raw) {
  const globs = raw.flatMap((v) => v.split(',')).map((v) => v.trim().replaceAll('\\', '/').replace(/^\.\//, '')).filter(Boolean)
    .map((v) => (v.endsWith('/') ? `${v}**` : v));
  if (!globs.length) refuse('Name the files with --paths "dir/file.ts,dir/sub/**".');
  const tracked = lines(git(repo.root, 'ls-files'));
  for (const g of globs) {
    if (/^[*?]/.test(g) || /^([a-z]:)?\//i.test(g) || g.startsWith('..')) refuse(`"${g}" is too broad or outside the repo. Start with a real folder or file name.`);
    const hit = tracked.filter((f) => globToRegExp(g).test(f)).length;
    if (tracked.length >= 50 && hit > tracked.length * 0.25) refuse(`"${g}" covers ${hit} of ${tracked.length} files. Name only what this item needs.`);
  }
  return globs;
}

// ---- roadmap ----
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const statusCell = (line) => (line.trim().startsWith('|') ? line.split('|').slice(1, -1).map((c) => c.trim()).find((c) => !/\*\*/.test(c)) ?? '' : '');
const looksClosed = (line) => CLOSED_STATUS.test(statusCell(line)) || /^\s*[-*]\s*\[x\]/i.test(line) || /^\s*[-*]\s*~~/.test(line);

/** The IDs that have their own row in the committed KNOWN_ISSUES.md, in lower case. */
function knownIds(repo) {
  let text = '';
  try { text = git(repo.root, 'show', `HEAD:${ISSUES}`); } catch { return []; }
  const firstCell = (line) => line.replace(/^\s*\|/, '').split('|')[0].replace(/\[([^\]]*)\]\([^)]*\)/, '$1').replace(/[*`~]/g, '').trim().toLowerCase();
  return text.split(/\r?\n/).filter((line) => line.includes('|')).map(firstCell);
}
function readRoadmap(repo, path) {
  let text;
  try { text = git(repo.root, 'show', `HEAD:${path}`); } catch { refuse(`${path} is not committed at HEAD. The lock reads the committed roadmap, so new rows cannot be added and picked in one go.`); }
  const headings = [];
  return text.split(/\r?\n/).map((line, n) => {
    const h = /^(#{1,6})\s+(.*)/.exec(line);
    if (h) { headings.length = h[1].length - 1; headings[h[1].length - 1] = h[2]; }
    const section = headings.filter(Boolean);
    return { n: n + 1, path, line, section, isEntry: Boolean(h) || /^\s*(\||[-*]\s|\d+[.)]\s)/.test(line), closed: section.some((s) => CLOSED_HEADING.test(s)) || looksClosed(line) };
  });
}
function findItem(entries, id) {
  const idLike = /[A-Z]/.test(id) && /[-\d]/.test(id) && !/\s/.test(id);
  if (!idLike && id.length < 12) refuse(`"${id}" is too vague. Use the roadmap ID, or at least 12 characters copied from its row.`);
  const re = new RegExp(`(?<![\\w-])${escapeRe(id)}(?![\\w-])`);
  const hits = entries.filter((e) => e.isEntry && re.test(e.line));
  return { open: hits.find((e) => !e.closed), closed: hits[0] };
}
/** Open rows whose bold ID sits above the lowest picked row: picking past one needs a stated reason. */
function rowsPassedOver(entries, picked, ids) {
  const last = Math.max(...picked.map((p) => entries.indexOf(p)));
  const seen = new Set();
  return entries.slice(0, last).flatMap((e) => {
    const id = !e.closed && /^\s*(\||[-*]\s|\d+[.)]\s)/.test(e.line) && /\*\*([A-Z][A-Za-z0-9]*(?:[-_.][A-Za-z0-9]+)+)\*\*/.exec(e.line)?.[1];
    if (!id || ids.includes(id) || seen.has(id)) return [];
    seen.add(id);
    return [{ id, where: `${e.path}:${e.n}` }];
  });
}

// ---- audit ----
function audit(repo, state) {
  const globs = allowedGlobs(state);
  const outside = (files) => [...new Set(files)].filter((f) => !matches(f, globs));
  const recorded = outside([...lines(git(repo.root, 'diff', '--name-only', '--no-renames', `${state.base}..HEAD`)), ...lines(git(repo.root, 'diff', '--name-only', '--no-renames', '--cached'))]);
  const tracked = lines(git(repo.root, 'diff', '--name-only', '--no-renames'));
  const unstaged = outside([...tracked, ...lines(git(repo.root, 'ls-files', '--others', '--exclude-standard'))])
    .filter((f) => !recorded.includes(f));
  const old = (f) => (state.dirtyAtLock ?? []).includes(f);
  // "held" were already changed when the scope was locked: not this cycle's, but a commit that stages by itself would
  // take them. "heldTracked" leaves out the untracked ones, which "git commit -a" cannot take.
  const held = unstaged.filter(old);
  return { recorded, loose: unstaged.filter((f) => !old(f)), held, heldTracked: held.filter((f) => tracked.includes(f)) };
}
/** True for a file that was already changed when the scope was locked, has not changed since and is still not committed: not this cycle's. */
const untouched = (repo, state, f) => (state.dirtyAtLock ?? []).includes(f) && !git(repo.root, 'diff', '--name-only', '--no-renames', state.base, 'HEAD', '--', `:(literal)${f}`)
  && (!(f in (state.dirtyHashes ?? {})) || state.dirtyHashes[f] === hashOf(repo, f));
/** Files inside the scope with changes that no commit holds. One already changed when the scope was locked counts only if it changed again. */
function uncommittedInScope(repo, state, globs = allowedGlobs(state)) {
  const changed = [...lines(git(repo.root, 'diff', '--name-only', '--no-renames', 'HEAD')), ...lines(git(repo.root, 'diff', '--name-only', '--no-renames', '--cached')),
    ...lines(git(repo.root, 'ls-files', '--others', '--exclude-standard'))];
  return [...new Set(changed)].filter((f) => matches(f, globs) && !untouched(repo, state, f));
}
/** The content id of a path in the work tree. "gone" only when nothing is there; what cannot be read never compares equal. */
function hashOf(repo, file) {
  const path = join(repo.root, file);
  const unreadable = () => `unreadable:${randomUUID()}`;
  let stat;
  try { stat = lstatSync(path); } catch (e) { return e.code === 'ENOENT' ? 'gone' : unreadable(); }
  try {
    if (stat.isSymbolicLink()) return `link:${readlinkSync(path)}`;
    if (stat.isDirectory() && existsSync(join(path, '.git'))) return `repo:${git(path, 'rev-parse', 'HEAD')}`; // a submodule
    if (stat.isFile()) return git(repo.root, 'hash-object', '--', file); // never for a FIFO, which would block it
  } catch { /* unreadable */ }
  return unreadable();
}
/** The same for many files with one git process; a file that is missing, odd or oddly named is hashed on its own. */
function hashesOf(repo, files) {
  const plainFile = (f) => { try { return !f.includes('\n') && lstatSync(join(repo.root, f)).isFile(); } catch { return false; } };
  const batch = files.filter(plainFile);
  let ids = [];
  try {
    if (batch.length) ids = lines(execFileSync('git', ['hash-object', '--stdin-paths'], { cwd: repo.root, input: `${batch.join('\n')}\n`, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 1 << 28 }));
  } catch { ids = []; }
  const known = ids.length === batch.length ? Object.fromEntries(batch.map((f, n) => [f, ids[n]])) : {};
  return Object.fromEntries(files.map((f) => [f, known[f] ?? hashOf(repo, f)]));
}

// ---- quality steps ----
/** The bookkeeping files are not the work: a proof neither covers them nor goes stale with them. */
const isWork = (state, f) => !matches(f, BOOKS) && !(state.roadmaps ?? []).includes(f);
const itemGlobs = (state) => state.items.flatMap((i) => i.paths ?? []);
/** Each file matching the globs that differs from the locked commit, with the hash it has now. */
function changedIn(repo, state, globs) {
  const files = [...lines(git(repo.root, 'diff', '--name-only', '--no-renames', state.base)), ...lines(git(repo.root, 'ls-files', '--others', '--exclude-standard'))];
  return hashesOf(repo, [...new Set(files)].filter((f) => matches(f, globs) && isWork(state, f) && !untouched(repo, state, f)));
}
/**
 * What an item changed. A pass that found nothing to fix changes only the map: that counts when the item names the map
 * and is not blocked, and the map changed since the item was started. PASS is not a hash, so a later row makes no proof stale.
 */
const PASS = 'updated by a pass';
function changedBy(repo, state, item) {
  const globs = item.paths ?? [];
  const work = changedIn(repo, state, globs);
  const hadCode = STEPS.some((step) => Object.keys(item.steps?.[step]?.files ?? {}).some((f) => f !== MAP));
  const pass = !Object.keys(work).length && !hadCode && globs.includes(MAP) && item.status !== 'blocked' && blobAt(repo, 'HEAD', MAP) !== (item.mapFrom ?? blobAt(repo, state.base, MAP));
  return pass ? { [MAP]: PASS } : work;
}
/** Closes an item. The map as it is now cannot yet hold the proofs of what the item changed, so finish asks for a newer one. */
function close(repo, state, item, fields) {
  if (Object.keys(changedIn(repo, state, item.paths ?? [])).length) item.mapAt = blobAt(repo, 'HEAD', MAP);
  Object.assign(item, fields, { from: roundsFrom(repo, state) }); // what the gate finds gets its own rounds
  save(repo, state);
}

// ---- standing still ----
/**
 * From when rounds are counted. Time and not a commit, because the work may be on another branch or in a worktree, and
 * a rebase keeps the time a commit was written. "seen" settles the commits of this same second.
 */
function roundsFrom(repo, state) {
  const at = Math.floor(Date.now() / 1000);
  const rows = lines(git(repo.root, 'log', '--branches', 'HEAD', '--not', state.base, '--format=%H %at')).map((row) => row.split(' '));
  return { at, seen: rows.filter(([, written]) => Number(written) >= at).map(([id]) => id) };
}
/** Commits on this branch, written since then, that changed the item's own files. A merge counts once. */
function rounds(repo, state, item) {
  if (!item.from) return 0;
  const log = git(repo.root, 'log', '--first-parent', '-m', '--name-only', '--no-renames', '--format=%x00%H %at', `${state.base}..HEAD`);
  return log.split('\0').slice(1).filter((entry) => {
    const [head, ...files] = lines(entry);
    const [id, written] = head.split(' ');
    return Number(written) >= item.from.at && !item.from.seen.includes(id) && files.some((f) => isWork(state, f) && matches(f, item.paths ?? []));
  }).length;
}
/** Why an item may not be edited further without the owner, or ''. */
function stalled(repo, state, item) {
  if (!owesResult(item)) return '';
  const count = rounds(repo, state, item);
  if (count < MAX_ROUNDS) return '';
  const ask = `Stop and tell the owner where it stands. To go on, they send: approve more: ${item.id} rounds`;
  return resultMissing(item)
    ? `${item.id} has had ${count} commits and its result was not shown yet: "${item.result}". If it works now, show it on real data and record it with: scope.mjs prove ${item.id} result --proof "...". If not: ${ask}`
    : `${item.id} has had ${count} commits since its result was shown or skipped, or since it was closed. Close what is done and give what is left a row in ${ISSUES}. ${ask}`;
}
/** One line of the log for each review: the cycle, whose review it is, and a token of its own. */
const reviewKey = (state, owner) => `${state.lockedAt} ${owner.id}\t`;
function reviewLines(repo, state, owner) {
  let log = '';
  try { log = readFileSync(join(repo.common, REVIEWS), 'utf8'); } catch (e) { if (e.code !== 'ENOENT') throw e; }
  return lines(log).filter((line) => line.startsWith(reviewKey(state, owner)));
}
const reviewsUsed = (repo, state, owner) => reviewLines(repo, state, owner).length - (owner.reviewsFrom ?? 0);
/** Whose review it is: the item its description names, else the active one; once every item is closed, the gate's. */
function reviewOwner(state, description = '') {
  const named = state.items.find((i) => i.paths && new RegExp(`(?<![\\w-])${escapeRe(i.id)}(?![\\w-])`, 'i').test(description));
  if (stillOpen(state).length) return named ?? state.items.find((i) => i.status === 'active') ?? state.items.filter((i) => i.paths).at(-1);
  return state.items.some((i) => i.result) ? (state.gateReviews ??= { id: 'gate', result: 'the gate', status: 'blocked' }) : undefined;
}
/**
 * The files whose present content none of the records has seen: the changed ones, and those of the own record that are
 * no longer changes here (reverted, or another branch is checked out).
 */
function unproven(repo, now, records, own = {}) {
  const all = { ...now, ...hashesOf(repo, Object.keys(own).filter((f) => !Object.hasOwn(now, f))) };
  return Object.keys(all).filter((f) => !records.some((files) => files?.[f] === all[f]));
}
const skipLine = (picks) => `approve skip: ${[...picks, 'gate'].join(', ')}`;
const NOT_HERE = 'Switch to the branch that holds the work (or merge it) and prove again. If the change was taken out on purpose, ask the owner to send';
/** The branch that holds a proven commit when this one does not, or ''. Then the proof is not stale: the folder is on another branch. */
function provenOn(repo, head) {
  if (!head) return '';
  try { git(repo.root, 'merge-base', '--is-ancestor', head, 'HEAD'); return ''; } catch { /* not in the history of this branch */ }
  try { return lines(git(repo.root, 'for-each-ref', '--contains', head, '--format=%(refname:short)', 'refs/heads'))[0] ?? ''; } catch { return ''; }
}
/** Some of the proven work is no change here at all, so this is not a later edit of it. */
const workIsElsewhere = (own, now) => Object.keys(own).some((f) => !Object.hasOwn(now, f));
function verdict(repo, record, unseen, stales, elsewhere) {
  if (!record) return { word: 'MISSING', files: [] };
  if (record.skippedByOwner) return { word: 'SKIPPED BY OWNER', files: [] };
  const files = unseen();
  return { word: stales && files.length ? 'STALE' : 'ok', files, branch: files.length && elsewhere() ? provenOn(repo, record.head) : '' };
}
/**
 * Another item's proof of the same step covers a shared file, so two items do not make each other stale. The proof of a
 * pass covers no code: once the item has code that nobody proved, the step is missing.
 */
function stepVerdict(repo, state, item, step, now) {
  const { [MAP]: mark, ...own } = item.steps?.[step]?.files ?? {};
  const found = verdict(repo, item.steps?.[step], () => unproven(repo, now, state.items.map((i) => i.steps?.[step]?.files), own), STALES.includes(step), () => workIsElsewhere(own, now));
  return mark === PASS && found.files.length ? { word: 'MISSING', files: [] } : found;
}
function gateVerdict(repo, state, shared) {
  const over = (globs, files) => unproven(repo, changedIn(repo, state, globs), [files], files);
  return verdict(repo, state.gate, () => [...new Set([
    ...over(itemGlobs(state), state.gate.files),
    ...(shared ? over(state.shared ?? [], state.gate.shared) : []),
  ])], true, () => workIsElsewhere(state.gate.files ?? {}, changedIn(repo, state, itemGlobs(state))));
}
const count = (files) => `${files.length} file${files.length === 1 ? '' : 's'}`;
const shown = ({ word, files, branch }) => (branch ? `NOT ON THIS BRANCH (proven on ${branch})` : word === 'STALE' ? `STALE (${count(files)})` : files.length ? `ok (${count(files)} changed since)` : word);
const gapLine = (name, { word, files, branch }) => (word === 'MISSING' ? `${name} MISSING` : word !== 'STALE' ? ''
  : `${name} STALE (${branch ? `proven on ${branch}, which is not merged here, so switch to it or merge it before you repeat the step` : 'changed since the proof'}: ${files.join(', ')})`);
/** Every proof still owed. Every check asks here. */
function gaps(repo, state, { gate = false, shared = false, items = state.items } = {}) {
  const found = items.flatMap((item) => {
    const now = changedBy(repo, state, item);
    if (item.status === 'blocked' && !Object.keys(now).length) return [];
    return stepsOf(item).map((step) => gapLine(`${item.id}: ${step}`, stepVerdict(repo, state, item, step, now)));
  });
  if (gate) found.push(gapLine('gate', gateVerdict(repo, state, shared)));
  return found.filter(Boolean);
}
const records = (state) => [...state.items.flatMap((i) => STEPS.map((step) => [`${i.id} ${step}`, i.steps?.[step]])), ['gate', state.gate]].filter(([, r]) => r);
const stillOpen = (state) => state.items.filter((i) => !['done', 'blocked'].includes(i.status));
/** What stops a tag or a deploy, or ''. */
function unready(repo, state) {
  const open = stillOpen(state).map((i) => i.id);
  const loose = uncommittedInScope(repo, state, itemGlobs(state)).filter((f) => isWork(state, f));
  const owed = gaps(repo, state, { gate: true, shared: true });
  const why = [open.length && `still open: ${open.join(', ')}`, loose.length && `not committed: ${loose.join(', ')}`, owed.length && `not proven: ${owed.join('; ')}`].filter(Boolean);
  return why.length ? `${why.join('. ')}. Record each step with scope.mjs prove, or the owner sends: approve skip: <ID> <step>.` : '';
}
/** The words of a proof, refused when they cannot be evidence. */
function evidence(values, flag, skip) {
  const text = values?.[0]?.trim() ?? '';
  if (NOT_RUN.test(text)) refuse(`"${text}" says the step did not run. Run it, or ask the owner to send: approve skip: ${skip}`);
  if (text.length < 15 || text.startsWith('--')) refuse(`${flag} needs at least 15 characters saying what ran and what it showed.`);
  return text;
}
const fixHint = 'Undo or unstage them, or, only if the item cannot ship without them, run: scope.mjs widen <ID> --paths "..." --why "...". Anything else goes in "Other work noticed" in the final report.';

// ---- commands ----
function options(argv) {
  const out = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    if (!argv[i].startsWith('--')) out._.push(argv[i]);
    else if (argv[i] === '--dry-run') out.dryRun = true;
    else if (argv[i] === '--nothing-open') out.nothingOpen = true;
    else if (argv[i] === '--leave-uncommitted') out.leaveUncommitted = true;
    else (out[argv[i].slice(2)] ??= []).push(argv[++i] ?? '');
  }
  return out;
}
const pair = (text) => { const at = text.indexOf('='); return at < 0 ? [text.trim(), ''] : [text.slice(0, at).trim(), text.slice(at + 1).trim()]; };
const needActive = (state) => { if (state.phase !== 'active') refuse('No scope is locked. Run: scope.mjs lock --roadmap <file> --item "ID=what ships"'); };
function itemOf(state, id) {
  needActive(state);
  return state.items.find((i) => i.id === id) ?? refuse(`${id} is not in the locked scope (${state.items.map((i) => i.id).join(', ')}). Do not start it. List it under "Other work noticed".`);
}
const ownerLine = (step, r) => (r?.skippedByOwner ? `  SKIPPED BY OWNER: ${step}, by the line "${r.line}"` : '');
function stepLines(repo, state, item) {
  const now = item.paths && changedBy(repo, state, item);
  const verdicts = now ? stepsOf(item).map((step) => [step, stepVerdict(repo, state, item, step, now)]) : [];
  const branch = verdicts.find(([, v]) => v.branch)?.[1].branch;
  return [now ? `  steps: ${verdicts.map(([step, v]) => `${step} ${shown(v)}`).join(' | ')}${owesMutation(item) ? '' : ' | mutation not needed'}` : '',
    branch ? `  ANOTHER BRANCH: the work of ${item.id} was proven on ${branch}, and this folder is not on it. Run status there before you repeat a step.` : '', ...STEPS.map((step) => ownerLine(step, item.steps?.[step]))];
}
function describe(repo, state) {
  const said = state.approved?.length ? `the owner's approvals in chat: ${state.approved.join(', ')}` : '';
  if (state.phase === 'none') return ['No scope is locked.', said].filter(Boolean).join('\n');
  const rows = state.items.map((i) => [
    `${i.id} | ${i.status} | ${i.title || '-'} | ${i.source}`,
    i.result ? `  result to show: ${i.result}` : '', i.paths && i.result ? `  used: ${owesResult(i) ? `${rounds(repo, state, i)} of ${MAX_ROUNDS} rounds, ` : ''}${reviewsUsed(repo, state, i)} of ${MAX_REVIEWS} reviews` : '',
    i.paths ? `  files: ${i.paths.join(', ')}` : '', ...(i.widened ?? []).map((w) => `  WIDENED: ${w.paths.join(', ')} because ${w.why}`),
    i.proof ? `  proof: ${i.proof}` : '', i.reason ? `  blocked: ${i.reason}` : '', ...stepLines(repo, state, i),
  ].filter(Boolean).join('\n'));
  return [`Scope ${state.phase} since ${state.lockedAt}, base ${state.base.slice(0, 9)}`, ...rows, `gate: ${shown(gateVerdict(repo, state, true))}`, ownerLine('gate', state.gate),
    state.shared?.length ? `shared files: ${state.shared.join(', ')}` : '', said, ...(state.skipped ?? []).map((s) => `passed over: ${s.id} (${s.where}) because ${s.reason}`)].filter(Boolean).join('\n');
}

const commands = {
  lock(repo, state, o) {
    if (state.phase === 'active') refuse(`A scope is already locked. Finish it first.\n${describe(repo, state)}`);
    if (state.phase === 'finished') refuse('This cycle is finished. Report and stop; a new one starts with the owner\'s next message.');
    if (!o.item?.length) refuse('Name each item: --item "ID=what ships".');
    if (!o.dryRun) needHook(repo, 'Nothing was locked: a lock that the hook does not guard blocks nothing.');
    const picked = o.item.map(pair);
    const ids = picked.map(([id]) => id);
    if (new Set(ids).size !== ids.length) refuse('The same item is listed twice.');
    const roadmaps = (o.roadmap ?? []).map((p) => below(repo.root, resolve(real(process.cwd()), p)) ?? refuse(`${p} is outside this repo.`));
    const own = roadmaps.find((p) => matches(p, BOOKS));
    if (own) refuse(`${own} is written by the cycles themselves, so it cannot be the roadmap. What it lists needs a roadmap row, or the owner's: approve scope: <its ID>`);
    const entries = roadmaps.flatMap((p) => readRoadmap(repo, p));
    const rows = [];
    const items = picked.map(([id, title]) => {
      const { open, closed } = findItem(entries, id);
      if (open) { rows.push(open); return { id, title, status: 'queued', source: `${open.path}:${open.n}` }; }
      if (STANDING.includes(id)) return { id, title, status: 'queued', source: 'standing item' };
      if (state.approved.includes(id.toLowerCase())) return { id, title, status: 'queued', source: 'approved by the owner in chat' };
      refuse(`${id} is ${closed ? `closed, frozen or deferred (${closed.path}:${closed.n})` : 'not on the roadmap'}. Drop it, or ask the owner to send: approve scope: ${id}`);
    });
    const reasons = new Map((o.skip ?? []).map(pair));
    const skipped = (rows.length ? rowsPassedOver(entries, rows, ids) : []).map((r) => ({ ...r, reason: reasons.get(r.id) }));
    const silent = skipped.filter((s) => !s.reason);
    if (silent.length) refuse(`These open rows come first:\n${silent.map((s) => `  ${s.id} (${s.where})`).join('\n')}\nPick them, or give a reason for each: --skip "ID=reason"`);
    const known = knownIds(repo);
    const results = new Map((o.result ?? []).map(pair));
    const vague = items.filter((i) => { const said = results.get(i.id) ?? ''; return said.length < 15 || said.toLowerCase() === i.title.toLowerCase(); }).map((i) => i.id);
    if (vague.length) refuse(`Name one result a person can see for ${vague.join(', ')}, in at least 15 characters and not the title again: --result "ID=a wall sent from app A arrives in app B with the right type"`);
    const unknown = [...results.keys()].filter((id) => !ids.includes(id));
    if (unknown.length) refuse(`--result names ${unknown.join(', ')}, which is not an item of this lock.`);
    for (const item of items) Object.assign(item, { known: known.includes(item.id.toLowerCase()), result: results.get(item.id) });
    const next = { ...state, phase: 'active', lockedAt: new Date().toISOString(), base: git(repo.root, 'rev-parse', 'HEAD'), roadmaps, items, skipped, gate: null,
      shared: o.shared ? checkGlobs(repo, o.shared) : [],
      dirtyAtLock: [...lines(git(repo.root, 'diff', '--name-only', '--no-renames', 'HEAD')),...lines(git(repo.root, 'ls-files', '--others', '--exclude-standard'))] };
    next.dirtyHashes = hashesOf(repo, next.dirtyAtLock);
    if (!o.dryRun) { rmSync(join(repo.common, REVIEWS), { force: true }); save(repo, next); }
    return `${o.dryRun ? 'DRY RUN, nothing saved\n' : ''}${describe(repo, next)}\n${hookState(repo, next)}`;
  },
  start(repo, state, o) {
    const item = itemOf(state, o._[0]);
    if (item.status !== 'queued') refuse(`${item.id} is already ${item.status}.`);
    needHook(repo, `${item.id} was not started.`);
    const before = state.items.slice(0, state.items.indexOf(item)).filter((i) => !['done', 'blocked'].includes(i.status));
    if (before.length) refuse(`Finish ${before[0].id} first (${before[0].status}). Items run in priority order.`);
    item.paths = checkGlobs(repo, o.paths ?? []);
    Object.assign(item, { status: 'active', mapFrom: blobAt(repo, 'HEAD', MAP), from: roundsFrom(repo, state) });
    save(repo, state);
    return describe(repo, state);
  },
  widen(repo, state, o) {
    const item = itemOf(state, o._[0]);
    if (!item.paths) refuse(`Start ${item.id} first.`);
    const why = o.why?.[0]?.trim();
    if (!why || why.length < 15) refuse(`Say why ${item.id} cannot ship without these files: --why "..."`);
    const used = (item.widened ?? []).length;
    if (used >= MAX_WIDEN + (item.moreFiles ?? 0)) refuse(`${item.id} was already widened ${used} times. Tell the owner which files and why. For one more widening they send: approve more: ${item.id} files`);
    const paths = checkGlobs(repo, o.paths ?? []);
    (item.widened ??= []).push({ paths, why });
    item.paths.push(...paths);
    save(repo, state);
    return describe(repo, state);
  },
  prove(repo, state, o) {
    needActive(state);
    const [id, step] = o._;
    const at = () => ({ at: new Date().toISOString(), head: git(repo.root, 'rev-parse', 'HEAD') });
    if (id === 'gate' && !step) {
      const open = stillOpen(state).map((i) => i.id);
      if (open.length) refuse(`The gate runs on the finished work, and these are neither done nor blocked: ${open.join(', ')}.`);
      const loose = uncommittedInScope(repo, state, [...itemGlobs(state), ...(state.shared ?? [])]).filter((f) => isWork(state, f));
      if (loose.length) refuse(`The gate runs on committed, merged code. Commit first, then run it again. Still not committed: ${loose.join(', ')}`);
      const absent = state.items.filter((i) => i.status === 'done' && STEPS.some((s) => Object.keys(i.steps?.[s]?.files ?? {}).length) && !Object.keys(changedBy(repo, state, i)).length);
      if (absent.length) refuse(`${absent.map((i) => i.id).join(', ')} has proofs for changes that are not in this tree. ${NOT_HERE}: ${skipLine(absent.flatMap((i) => STALES.map((s) => `${i.id} ${s}`)))}`);
      state.gate = { proof: evidence(o.proof, '--proof', 'gate'), ...at(), files: changedIn(repo, state, itemGlobs(state)), shared: changedIn(repo, state, state.shared ?? []) };
    } else {
      const item = itemOf(state, id);
      if (!STEPS.includes(step)) refuse(`"${step ?? ''}" is not a step. The steps are: ${STEPS.join(', ')}, gate (without an ID).`);
      if (!item.paths) refuse(`Start ${item.id} first.`);
      const files = changedBy(repo, state, item);
      if (!Object.keys(files).length) {
        if (item.status !== 'blocked' && STEPS.some((s) => Object.keys(item.steps?.[s]?.files ?? {}).length)) {
          refuse(`There is nothing to prove: no file of ${item.id} differs from the locked commit in this tree. ${NOT_HERE}: ${skipLine(STALES.map((s) => `${item.id} ${s}`))}`);
        }
        refuse(item.status === 'blocked' ? `${item.id} is blocked with no changes, so there is nothing to prove.`
          : `There is nothing to prove: nothing has changed in this item's files yet. Do the work first, or ask the owner to send: approve skip: ${item.id} ${step}`);
      }
      if (AFTER_RESULT.includes(step) && resultMissing(item)) refuse(`${item.id} has not shown its result yet: "${item.result}". Show it once on real data and record it first: scope.mjs prove ${item.id} result --proof "..."`);
      const proof = evidence(o.proof, '--proof', `${item.id} ${step}`);
      const twin = STEPS.find((other) => other !== step && item.steps?.[other]?.proof?.toLowerCase() === proof.toLowerCase());
      if (twin) refuse(`This is the same proof as ${twin}. Say what the ${step} step itself ran and showed.`);
      const red = step === 'tests' ? { red: evidence(o.red, '--red (the test seen failing without the change)', `${item.id} ${step}`) } : {};
      if (step === 'result' && !item.steps?.result?.proof) item.from = roundsFrom(repo, state); // only the first showing starts new rounds
      (item.steps ??= {})[step] = { proof, ...red, ...at(), files };
    }
    save(repo, state);
    return describe(repo, state);
  },
  done(repo, state, o) {
    const item = itemOf(state, o._[0]);
    if (item.status !== 'active') refuse(`${item.id} is ${item.status}, not active.`);
    if (!o.proof?.[0]?.trim()) refuse('Give the evidence: --proof "test, browser or production check that passed"');
    const owed = gaps(repo, state, { items: [item] });
    if (owed.length) refuse(`${item.id} is not proven: ${owed.join('; ')}. Record each step with: scope.mjs prove ${item.id} <step> --proof "..."`);
    close(repo, state, item, { status: 'done', proof: o.proof[0].trim() });
    return describe(repo, state);
  },
  block(repo, state, o) {
    const item = itemOf(state, o._[0]);
    if (!o.why?.[0]?.trim()) refuse('Say what blocks it: --why "..."');
    close(repo, state, item, { status: 'blocked', reason: o.why[0].trim() });
    const changed = Object.keys(changedBy(repo, state, item)).length;
    return `${describe(repo, state)}${changed ? `\n${item.id} has changed files, so it still needs its proofs before a tag, a deploy or finish.` : ''}`;
  },
  status: (repo, state) => `${describe(repo, state)}\n${hookState(repo, state)}`,
  audit(repo, state) {
    needActive(state);
    const { recorded, loose } = audit(repo, state);
    if (recorded.length) refuse(`Out of scope, staged or committed since the lock:\n  ${recorded.join('\n  ')}\n${fixHint}`);
    return `In scope: every staged or committed file belongs to a locked item.${loose.length ? `\nWARNING, uncommitted and out of scope (yours to undo, or another session's):\n  ${loose.join('\n  ')}` : ''}`;
  },
  finish(repo, state, o = {}) {
    needActive(state);
    const open = stillOpen(state);
    if (open.length) refuse(`Still open: ${open.map((i) => `${i.id} (${i.status})`).join(', ')}. Mark each one done or blocked.`);
    const summary = commands.audit(repo, state);
    const blocked = state.items.filter((i) => i.status === 'blocked').map((i) => i.id);
    if (o.nothingOpen && blocked.length) refuse(`${blocked.join(', ')} is blocked, and blocked work stays open: it needs a row in ${ISSUES}. Run finish without --nothing-open.`);
    if (o.nothingOpen && isDirty(repo, ISSUES)) refuse(`${ISSUES} has changes that are not committed. Commit or undo them first: after finish nothing can be committed.`);
    const gap = o.nothingOpen ? '' : recordGap(repo, state, ISSUES, 'when an open item already has a row, add what this cycle learned to it');
    if (gap) refuse(`${gap}. Give every item this cycle noticed and did not fix a row there and commit it, then run finish. If this cycle leaves nothing new open, run finish --nothing-open.`);
    const stranded = uncommittedInScope(repo, state);
    if (stranded.length && !o.leaveUncommitted) refuse(`Not committed, inside the scope:\n  ${stranded.join('\n  ')}\nAfter finish nothing can be committed. Commit or undo them, or run finish --leave-uncommitted and list them in the final report.`);
    const owed = gaps(repo, state, { gate: true });
    if (owed.length) refuse(`Not proven: ${owed.join('; ')}. Record each with scope.mjs prove, or the owner sends: approve skip: <ID> <step>`);
    const skips = records(state).filter(([, r]) => r.skippedByOwner).map(([name]) => name);
    if (o.nothingOpen && skips.length) refuse(`${skips.join(', ')} was skipped by the owner, and a skipped step stays open: it needs a row in ${ISSUES}. Run finish without --nothing-open.`);
    // Asked last, because the map is filled from the proofs. A cycle that changed no file of an item has nothing to map.
    const owes = state.items.some((i) => Object.keys(changedBy(repo, state, i)).length);
    const unmapped = owes ? recordGap(repo, state, MAP, 'update the rows of the blocks this cycle changed', state.items) : '';
    if (unmapped) refuse(`${unmapped}. Record there what each changed block went through, from the proofs, and commit it, then run finish. refactor-template.md in the skill's folder shows the form.`);
    save(repo, { ...state, phase: 'finished', approved: [] });
    const proofs = records(state).filter(([, r]) => r.proof).map(([name, r]) => `proof of ${name}: ${r.proof}${r.red ? ` (red: ${r.red})` : ''}\n`).join('');
    const left = `${o.nothingOpen ? `Nothing new stays open, by your word: ${ISSUES} was not required.\n` : ''}${stranded.length ? `Left uncommitted, by your word (list them in the final report):\n  ${stranded.join('\n  ')}\n` : ''}`;
    return `${summary}\n${describe(repo, { ...state, phase: 'finished' })}\n${proofs}${left}Cycle finished. Report and stop. Do not pick more work.`;
  },
};

// ---- hook ----
const deny = (reason) => ({ hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'deny', permissionDecisionReason: `Scope lock: ${reason}` } });
const notReady = (state) => state.phase === 'finished'
  ? 'this cycle is finished. Report and stop.'
  : 'no scope is locked for this repo. Pick the items and run scope.mjs lock before changing anything.';

const told = (text) => ({ hookSpecificOutput: { hookEventName: 'UserPromptSubmit', additionalContext: `Scope lock: ${text}` } });
/** The "<ID> <word>" pairs an "approve skip:" or "approve more:" message names, or null when any part of it is not exact. */
function readPicks(verb, known, prompt, state) {
  const said = new RegExp(`^approve ${verb}:[ \\t]*([^\\r\\n]+)$`, 'i').exec(prompt.trim());
  if (!said) return null;
  const picks = said[1].replace(/\.$/, '').split(',').map((piece) => {
    const words = piece.trim().split(/\s+/);
    const step = words.pop().toLowerCase();
    if (step === 'gate') return words.length || verb !== 'skip' ? null : { step };
    const id = words.join(' ').toLowerCase();
    const item = state.items.find((i) => i.id.toLowerCase() === id) ?? (id === 'gate' && step === 'reviews' && !stillOpen(state).length ? reviewOwner(state) : undefined);
    return item && known.includes(step) ? { item, step } : null;
  });
  return picks.every(Boolean) ? picks : null;
}
/** Only the owner's own message reaches this, so there is no command that skips a step. */
function onSkip(repo, state, prompt, session) {
  const picks = state.phase === 'active' && readPicks('skip', STEPS, prompt, state);
  if (!picks) {
    return told(`NOTHING was skipped${state.phase === 'active' ? '' : ': no scope is active'}. The exact form, alone on one line: approve skip: <ID> <step>, <ID> <step> (steps: ${STEPS.join(', ')}; "gate" alone for the gate). Tell the owner this reading in your reply.`);
  }
  const record = { skippedByOwner: true, at: new Date().toISOString(), line: prompt.trim(), session };
  for (const { item, step } of picks) {
    if (item) (item.steps ??= {})[step] = record; else state.gate = record;
    if (step === 'result') item.from = roundsFrom(repo, state);
  }
  save(repo, state);
  return told(`skipped by the owner: ${picks.map(({ item, step }) => (item ? `${item.id} ${step}` : step)).join(', ')}. Tell the owner this reading in your reply.`);
}
/** What the owner can allow more of. Each message allows one more portion, so letting an item in never lifts a limit for good. */
const MORE = {
  files: (repo, state, item) => { item.moreFiles = Math.max(item.moreFiles ?? 0, (item.widened ?? []).length - MAX_WIDEN) + 1; },
  rounds: (repo, state, item) => { item.from = roundsFrom(repo, state); },
  reviews: (repo, state, item) => { const used = reviewsUsed(repo, state, item); item.reviewsFrom = (item.reviewsFrom ?? 0) + Math.max(used - MAX_REVIEWS, 0) + 1; },
};
const MORE_SAID = { files: 'one more widening', rounds: `${MAX_ROUNDS} more rounds`, reviews: 'one more review' };
function onMore(repo, state, prompt) {
  const picks = state.phase === 'active' && readPicks('more', Object.keys(MORE), prompt, state);
  if (!picks) return told(`NOTHING more was allowed${state.phase === 'active' ? '' : ': no scope is active'}. The exact form, alone on one line: approve more: <ID> files (or rounds, or reviews). Tell the owner this reading in your reply.`);
  for (const { item, step } of picks) MORE[step](repo, state, item);
  save(repo, state);
  return told(`the owner allows ${picks.map(({ item, step }) => `${item.id} ${MORE_SAID[step]}`).join(', ')}. Tell the owner this reading in your reply.`);
}
function onUnlock(repo, state, session) {
  save(repo, { phase: 'unlocked', approved: [], session }); // first, so that nothing below can keep the lock on
  if (state.phase !== 'active') return null;
  const owed = gaps(repo, state, { gate: true, shared: true });
  return told(`unlocked. ${owed.length ? `Left unproven: ${owed.join('; ')}` : 'No step was left unproven'}. Tell the owner this list.`);
}

function onPrompt(repo, prompt, session) {
  if (/^\s*(<|Another Claude session)/.test(prompt)) return null; // notifications are not the owner speaking
  let state = load(repo, session);
  if (/^\s*unlock scope\b/i.test(prompt)) return onUnlock(repo, state, session);
  if (state.phase === 'finished') { rmSync(statePath(repo), { force: true }); state = { ...NONE }; }
  if (/^\s*approve skip\b/i.test(prompt)) return onSkip(repo, state, prompt, session);
  if (/^\s*approve more\b/i.test(prompt)) return onMore(repo, state, prompt);
  const said = /^\s*approve scope:?\s+([^\n]+)((?:\n[^\n]*)*)/i.exec(prompt);
  if (!said) return null;
  const { ids, titles, refused, unread } = readApproval(said[1], lines(said[2]).map((line) => line.trim()).filter(Boolean));
  const approved = [...ids, ...titles];
  if (approved.length) save(repo, { ...state, approved: [...new Set([...state.approved, ...approved])] });
  const list = (items) => `${items.slice(0, 4).map((item) => `"${item}"`).join(', ')}${items.length > 4 ? ` and ${items.length - 4} more` : ''}`;
  const parts = [
    refused.length ? `approved NOTHING. The whole message was set aside because of ${list(refused)}: a refusing or doubting word, a question, a sentence about an ID, or free text beside an ID voids it` : '',
    ids.length ? `approved the IDs ${list(ids)}` : '',
    titles.length ? `approved as item titles ${list(titles)} (each matches only an item with exactly that text, not an ID inside it)` : '',
    unread.length ? `did NOT read ${list(unread)}: only the first line counts, and everything after an ID and " - ", ":" or "(" is taken as the owner talking` : '',
    refused.length && state.approved.length ? `approvals from earlier messages still stand: ${list(state.approved)}` : '',
  ].filter(Boolean);
  return told(`the owner's line ${parts.length ? parts.join('; ') : 'approved nothing'}. Tell the owner this reading in your reply. `
    + 'The sure form is one ID per comma, alone, on one line: approve scope: V-1, V-2. A title goes in double quotes when it holds a refusing word or stands beside an ID.');
}
/**
 * What an "approve scope:" line approves. The pieces are separated by commas (a comma inside double quotes does not
 * split). A piece is read as one of:
 *   - one ID alone ("V-2"), or one double-quoted string and nothing else: approved as written;
 *   - an ID, then " - ", ":" or "(", then words that go on ("V-2 - also ..."): the ID is approved and the list ends,
 *     because the rest is the owner talking;
 *   - anything else: a free-text title ("a darker theme for the cart page"), approved only as that whole text.
 * It fails closed. Each of these voids the WHOLE message, earlier pieces included: a refusing word in a piece that is
 * read ("V-1, all except V-2"); a doubting word after an ID's mark ("V-2 - yes if legal agrees"); a question; a
 * sentence that names an ID anywhere but at its start; an ID that is not plainly written ("V-1/V-2"); unquoted free
 * text beside an ID ("V-1, scrap that"); and a part that is not read (after the list ended, or on a later line) but
 * begins by backing out ("V-2 - yes, but not yet"). After an ID and its mark only a few words that go on approve it.
 * The owner's own talk after "V-2 - also," is otherwise not judged. The reading is told back to the owner.
 */
const REFUSAL = /\b(no|not|never|none|nothing|neither|nor|but|bar|barring|except\w*|exclud\w*|without|unless|until|minus|instead|reject\w*|refus\w*|declin\w*|veto\w*|den(y|ied|ies)|skip\w*|omit\w*|ignor\w*|forget|hold|wait|later|paus\w*|defer\w*|postpon\w*|cancel\w*|drop\w*|remove\w*|scrap\w*|avoid\w*|dont|other than|apart from|aside from|save for|leave out)\b|n['’]t\b/i;
const DOUBT = /\b(if|maybe|perhaps|against|away|alone|leave|think|decide|unsure|changed my mind)\b/i;
const GOES_ON = /^(also|and|plus|yes|ok|okay|approved|approve|go|proceed|ship)$/i;
const BACKS_OUT = /^(actually|stop|sorry|oops|undo|revert|nope|nah|hmm)\b/i;
function readApproval(text, laterLines = []) {
  const ids = [];
  const titles = [];
  const loose = []; // unquoted free text
  const idLike = (word) => /[A-Z]/.test(word) && /[-\d]/.test(word);
  const bare = (word) => word.replace(/^[("“'‘*_~`\[]+|[)"”'’,.:;!?*_~`\]]+$/g, '');
  const sound = (id) => /^[A-Za-z0-9][\w.-]*$/.test(id) && !id.includes('..');
  const plain = (words) => words.replace(/[_*~`]+/g, ' '); // emphasis marks would hide a word from \b
  const pieces = (text.match(/(?:"[^"]*"|“[^”]*”|[^,])+/g) ?? []).map((s) => s.trim().replace(/[.;!\s]+$/, '')).filter(Boolean);
  const voided = (piece) => ({ ids: [], titles: [], refused: [piece], unread: [] });
  const backsOut = (part) => {
    const said = plain(part).trim().split(/\s+/);
    return BACKS_OUT.test(said.join(' ')) || REFUSAL.test(said.slice(0, 2).join(' ')) || (/\?$/.test(said.at(-1)) && said.length <= 3);
  };
  const done = (unread) => {
    const stop = unread.find(backsOut);
    if (stop) return voided(stop);
    if (ids.length && loose.length) return voided(loose[0]);
    return { ids: [...new Set(ids)], titles: [...new Set(titles)].filter(Boolean), refused: [], unread };
  };
  for (const [n, piece] of pieces.entries()) {
    if (/^(?:"[^"]*"|“[^”]*”)$/.test(piece)) { titles.push(piece.slice(1, -1).trim().toLowerCase()); continue; }
    if (piece.includes('?')) return voided(piece); // a question approves nothing
    const words = piece.split(/\s+/);
    if (words.length === 1 && idLike(bare(piece))) {
      if (!sound(bare(piece))) return voided(piece);
      ids.push(bare(piece).toLowerCase()); continue;
    }
    const lead = piece.match(/^(\S+?)(?::\s+|\s+[-–—]\s+|\s+\()(.*)$/);
    if (lead && idLike(bare(lead[1]))) {
      const talk = plain(lead[2]);
      if (REFUSAL.test(talk) || DOUBT.test(talk)) return voided(piece);
      if (sound(bare(lead[1])) && GOES_ON.test(talk.split(/[^\p{L}\p{N}'’]+/u).filter(Boolean)[0] ?? '')) {
        ids.push(bare(lead[1]).toLowerCase());
        titles.push(piece.toLowerCase());
        return done([...pieces.slice(n + 1), ...laterLines]);
      }
    }
    const rest = idLike(bare(words[0])) ? words.slice(1) : words;
    if (REFUSAL.test(plain(rest.join(' '))) || rest.some((word) => idLike(bare(word)))) return voided(piece);
    titles.push(piece.toLowerCase());
    loose.push(piece);
  }
  return done(laterLines);
}
/** The real target of an edit: symlinks followed, missing folders kept as typed. Null for a dangling symlink. */
function canonical(file) {
  if (existsSync(file)) return real(file);
  try { lstatSync(file); return null; } catch { /* a new file */ }
  let parent = dirname(file);
  while (!existsSync(parent)) parent = dirname(parent);
  return join(real(parent), relative(parent, file));
}
function onEdit(typed, session) {
  const file = canonical(typed);
  if (!file) return deny(`${typed} is a symlink to a file that does not exist. Edit the real path.`);
  if ([STATE, HEARTBEAT, REVIEWS].includes(basename(file)) || below(SELF_DIR, file) !== null) return deny('the lock and its script cannot be edited during a cycle.');
  if (file.split(/[\\/]/).includes('.git')) return deny('files inside .git cannot be edited during a cycle.');
  const repo = repoAt(dirname(file));
  if (!repo) return null;
  const rel = below(repo.root, file);
  if (rel === null) return null;
  try { git(repo.root, 'check-ignore', '-q', rel); return null; } catch { /* not ignored */ }
  const state = load(repo, session);
  if (state.phase === 'unlocked') return null;
  if (state.phase !== 'active') return deny(notReady(state));
  const now = state.items.find((i) => i.status === 'active');
  if (matches(rel, editableGlobs(state))) {
    if (!isWork(state, rel) || matches(rel, state.shared ?? [])) return null;
    const still = stalled(repo, state, now ?? state.items.findLast((i) => matches(rel, i.paths ?? [])));
    return still ? deny(still) : null;
  }
  const closed = state.items.find((i) => i !== now && matches(rel, i.paths ?? []));
  if (closed) return deny(`${rel} belongs to ${closed.id}, which is ${closed.status}, so it is closed. ${now ? `Only if ${now.id} cannot show its result without it, run: scope.mjs widen ${now.id} --paths "${rel}" --why "...". Anything else` : 'Start the next item. What you noticed here'} gets a row in ${ISSUES}.`);
  return deny(now ? `${rel} is not part of ${now.id}. ${fixHint}` : `${rel} is outside the scope and no item is started. Run: scope.mjs start <ID> --paths "..."`);
}
const DEPLOY_SCRIPT = /(^|[\\/])[\w.-]*deploy[\w.-]*\.(sh|mjs|js|ts|py|ps1|cmd|bat)$/i;
const WRAPPER = /^(sudo|exec|nohup|time|timeout|env|bash|sh|zsh|dash|command|eval|xargs|powershell|pwsh|cmd|wsl|iex|invoke-expression)$/;
/** Kept apart from the wrappers: their quoted arguments are code or text, not shell commands to read. */
const INTERPRETER = /^(node|deno|tsx|ts-node|npx|python3?|py)$/;
/** A deploy-named script whose name says it is a test ships nothing. */
const TEST_SCRIPT = /^tests?[-_.]|[-_.](test|spec)\.[a-z0-9]+$|\.(test|spec)\./i;
const VALUE_OPTION = /^--(message|file|template|author|date|cleanup|reuse-message|reedit-message|fixup|squash|trailer)$/;
const PLAIN_OPTION = /^--(amend|(no-)?edit|(no-)?signoff|(no-)?verify|quiet|verbose|(no-)?gpg-sign|allow-empty|allow-empty-message|reset-author|(no-)?status|dry-run|(message|file|template|author|date|cleanup|reuse-message|reedit-message|fixup|squash|trailer|gpg-sign)=.*)$/;
/** Git commands that change what a later commit, push or deploy contains. */
const CHANGES_CONTENT = /^(rm|mv|apply|am|cherry-pick|merge|pull|revert|rebase|update-index|checkout|switch|restore|reset|stash|read-tree|commit-tree|update-ref)$/;
const toolName = (word = '') => word.split(/[\\/]/).pop().replace(/\.(exe|cmd)$/i, '').toLowerCase();
/** True unless every argument of `git commit` is known to add no unstaged content. */
function commitsUnstaged(args) {
  for (let i = 0; i < args.length; i++) {
    const short = /^-([esnqvS]*)([mFCct]?)(.*)$/.exec(args[i]);
    if (VALUE_OPTION.test(args[i])) i++;
    else if (PLAIN_OPTION.test(args[i])) continue;
    else if (short && args[i].length > 1 && !args[i].startsWith('--') && (short[2] || !short[3])) { if (short[2] && !short[3]) i++; }
    else return true;
  }
  return false;
}
/** Commands that only read a file they are given, so one of them behind a wrapper runs no deploy script. */
const READER = /^(shellcheck|shfmt|cat|head|tail|less|more|grep|rg|wc|ls|stat|file|diff|sha256sum)$/;
/** True when the deploy script is only checked or read: `before` holds the words ahead of it, `args` those after it. */
function onlyLooks(before, args) {
  const names = before.map(toolName);
  const option = (shell, pattern) => { const at = names.findIndex((n) => shell.test(n)); return at >= 0 && before.slice(at + 1).some((w) => pattern.test(w)); };
  if (option(/^(bash|sh|zsh|dash)$/, /^-(?![a-z]*c)[a-z]*n[a-z]*$/) || option(/^node$/, /^(-c|--check)$/)) return true;
  let i = 0; // step over wrappers, their options, durations and settings to the first command
  while (i < before.length && (/^(sudo|env|time|timeout|nohup|exec)$/.test(names[i]) || /^(-|[A-Za-z_]\w*=|\d+(\.\d+)?[smhd]?$)/.test(before[i]))) i += /^-[ugks]$/.test(before[i]) ? 2 : 1;
  if (READER.test(names[i] ?? '')) return true;
  const given = args.join(' ').replace(/\d*>+\s*(&?\d|\S+)?/g, ' ').split(/\s+/).filter(Boolean);
  return given.length > 0 && given.every((w) => /^(--help|-h|--list-homes)$/.test(w));
}
/** A quoted value of a message option, or else a comment, a quoted string or an escaped character, which stay as they are. */
const MESSAGE = /((?<![^\s;&|()])(?:-[aeinopqsvzS]*m|--(?:message|proof|red|why))(?:\s*=\s*|\s*))("(?:\\[\s\S]|[^"\\])*"|'[^']*')|(?<![^\s;&|()])#[^\n]*|"(?:\\[\s\S]|[^"\\])*"|'[^']*'|\\[\s\S]/g;
/** A heredoc fed to one of these is code, not text. */
const SHELL_FED = /(?<![\w.-])(bash|sh|zsh|dash|ksh|pwsh|powershell|cmd|wsl|ssh|eval|source|xargs|iex|node|python3?|py)(?![\w.-])/;
function withoutHeredocs(command) {
  const out = [];
  let open = null;
  for (const line of command.split('\n')) {
    if (open) {
      if (line.trim() !== open.end) { open.body.push(line); continue; }
      if (open.fed || (!open.literal && /\$\(|`/.test(open.body.join('\n')))) out.push(...open.body);
      open = null;
    } else {
      const start = /(?<!<)<<(?!<)-?[ \t]*(\\?)(['"]?)([A-Za-z_]\w*)\2/.exec(line);
      if (start) open = { end: start[3], literal: Boolean(start[1] || start[2]), fed: SHELL_FED.test(line), body: [] };
    }
    out.push(line);
  }
  return [...out, ...(open?.body ?? [])].join('\n'); // no closing word: it was not a heredoc
}
/** The command without its message text, so that a quoted "git tag" or script name is not taken for a real one. */
const withoutMessages = (command) => withoutHeredocs(command).replace(MESSAGE, (all, option, value) => (
  option && !(value.startsWith('"') && /\$\(|(?<!\\)`/.test(value)) ? `${option}""` : all)); // a substitution does run
/** The words from what an interpreter runs: its options, and deno's "run", are stepped over. */
function interpreted(words) {
  let i = 0;
  while (INTERPRETER.test(toolName(words[i]))) { i++; while (words[i]?.startsWith('-') || words[i] === 'run') i++; }
  return words.slice(i);
}
/** A push that sends a tag publishes a release. */
const pushesTag = (args) => args.some((w, n) => /^--(tags|follow-tags|mirror)$/.test(w) || w.includes('refs/tags/') || (w === 'tag' && n + 1 < args.length));
/** Where a command commits, pushes, tags or deploys, and whether it also stages content the lock cannot see yet. */
function guardedSteps(command, cwd, seen = { staged: false, changed: false, lockAt: [] }) {
  let dir = cwd;
  const found = [];
  for (const raw of command.split(/&&|\|\||[;|&\n()`]/)) {
    let words = (raw.match(/(?:"[^"]*"|'[^']*'|[^\s"'])+/g) ?? []).map((w) => w.replace(/["']/g, ''));
    while (/^([A-Za-z_]\w*=.*|[{!]|if|then|else|elif|do|while|until)$/.test(words[0] ?? '')) words.shift();
    const all = words;
    if (WRAPPER.test(toolName(words[0]))) {
      for (const inner of words.slice(1).filter((w) => /\s/.test(w))) found.push(...guardedSteps(inner, dir, seen));
      words = words.slice(Math.max(1, words.findIndex((w, n) => n > 0 && (/^(git|gh|pnpm|npm|yarn|bun)$/.test(toolName(w)) || DEPLOY_SCRIPT.test(w)))));
    }
    words = interpreted(words);
    const tool = toolName(words[0]);
    if (/^(cd|chdir|pushd|sl|set-location|push-location)$/.test(tool)) {
      const target = words.slice(1).find((w) => !w.startsWith('-') && !/^\/d$/i.test(w));
      const next = target && resolve(dir, shellPath(target));
      if (next && existsSync(next)) dir = next; // an unreadable target keeps the current repo guarded
      continue;
    }
    let at = dir;
    if (tool === 'git') {
      let i = 1;
      while (words[i]?.startsWith('-')) {
        if (words[i] === '-C') { const next = resolve(at, shellPath(words[i + 1] ?? '')); if (existsSync(next)) at = next; }
        i += /^(-[Cc]|--git-dir|--work-tree|--namespace|--super-prefix|--config-env)$/.test(words[i]) ? 2 : 1;
      }
      const rest = words.slice(i + 1);
      const makesTag = words[i] === 'tag' && rest.some((w) => !w.startsWith('-')) && !rest.some((w) => /^(-l|--list|-n\d*|--contains|--points-at|--merged|-v|--verify)/.test(w));
      if (/^(add|stage)$/.test(words[i])) seen.staged = true;
      if (CHANGES_CONTENT.test(words[i]) && !(rest.length === 2 && /^(-b|-c|--create)$/.test(rest[0]))) seen.changed = true;
      const untags = makesTag && rest.some((w) => w === '-d' || w === '--delete');
      const kind = untags ? 'untag' : makesTag || (words[i] === 'push' && pushesTag(rest)) ? 'tag' : words[i];
      if (['commit', 'push'].includes(words[i]) || makesTag) found.push({ kind, at, changed: seen.changed, adds: seen.staged, unseen: seen.staged || (words[i] === 'commit' && commitsUnstaged(rest)) });
    } else {
      if (/scope\.mjs$/i.test(words[0] ?? '')) seen.lockAt.push(dir);
      const script = DEPLOY_SCRIPT.test(words[0] ?? '');
      const ships = script || (/^(pnpm|npm|yarn|bun)$/.test(tool) && words.slice(1).some((w) => /^(deploy|release|publish)([:\w-]*)$/.test(w)));
      const releases = tool === 'gh' && words.includes('release') && words.slice(words.indexOf('release') + 1).some((w) => /^(create|new)$/.test(w));
      const looks = script && onlyLooks(all.slice(0, all.length - words.length), words.slice(1));
      const kind = releases ? 'tag' : looks ? 'look' : script && TEST_SCRIPT.test(words[0].split(/[\\/]/).pop()) ? 'test-script' : 'deploy';
      if (ships || releases) found.push({ kind, at, changed: seen.changed, adds: seen.staged, unseen: seen.staged });
    }
  }
  return found;
}
/** Anything that can aim git at another repo, folder, index or configuration. */
const REDIRECTS_GIT = /\bGIT_(DIR|WORK_TREE|INDEX_FILE|COMMON_DIR|OBJECT_DIRECTORY|NAMESPACE|CONFIG\w*)\b|--(git-dir|work-tree|namespace)\b|core\.(worktree|bare)\b/i;
const unquoted = (command) => command.replace(/["'`^\\]/g, '');
/** Only the coordinator records an outcome, after reading what its subagent did. */
const RECORDS = /scope\.mjs\s+(prove|done|block)(?=\s|$)/i;
/** True unless every mention of the lock script, with shell quoting removed, is a known subcommand. */
function callsScriptOddly(command) {
  const plain = unquoted(command);
  const known = new RegExp(`^\\s+(${Object.keys(commands).join('|')})(?=\\s|$)`);
  return /UserPromptSubmit|hook_event_name/i.test(plain) || plain.split(/scope\.mjs/i).slice(1).some((after) => !known.test(after));
}
function onBash(command, cwd, session, fromSubagent) {
  if (callsScriptOddly(command)) return deny(`a command that names scope.mjs must run it with one of: ${Object.keys(commands).join(', ')}. Only Claude Code itself may call the hook; scope changes come from the owner's own message.`);
  if ([STATE, HEARTBEAT, REVIEWS].some((name) => command.includes(name))) return deny('do not touch the lock files. Use the scope.mjs commands.');
  if (fromSubagent && RECORDS.test(unquoted(command))) return deny('only the coordinator records prove, done and block. Report what you ran and what it showed; the coordinator records it.');
  const seen = { staged: false, changed: false, lockAt: fromSubagent || command.includes('scope.mjs') ? [cwd] : [] };
  const steps = guardedSteps(command, cwd, seen);
  for (const dir of new Set(seen.lockAt)) { const repo = repoAt(dir); if (repo) beat(repo, fromSubagent); } // also where a "cd" leads
  for (const { at, unseen, changed, adds } of steps) {
    const repo = repoAt(at);
    const state = repo && load(repo, session);
    if (state?.phase === 'unlocked') continue;
    if (REDIRECTS_GIT.test(command)) return deny('git may be pointed at another folder, index or configuration, so the lock cannot check it. Run it inside the repo, or with git -C <folder>.');
    if (!repo) continue;
    if (state.phase !== 'active') return deny(notReady(state));
    const { recorded, loose, held: everyHeld, heldTracked } = audit(repo, state);
    const held = adds ? everyHeld : heldTracked; // "git commit -a" alone cannot take an untracked file
    if (changed) return deny('this command changes the content and then commits, pushes, tags or deploys it before the lock can check it. Run the steps as separate commands.');
    if (recorded.length) return deny(`out of scope, staged or committed since the lock: ${recorded.join(', ')}. ${fixHint}`);
    if (unseen && (loose.length || held.length)) return deny(`this command stages and commits in one go while files outside the scope are changed (${[...loose, ...held].join(', ')}). Stage only the item's files with "git add <files>", then commit in a separate command.`);
  }
  // The proofs are asked of the command without its message text; the checks above read all of it.
  for (const { kind, at } of guardedSteps(withoutMessages(command), cwd)) {
    const repo = (kind === 'tag' || kind === 'deploy') && repoAt(at);
    const state = repo && load(repo, session);
    const owed = state?.phase === 'active' && unready(repo, state);
    if (owed) return deny(`${owed}${kind === 'deploy' ? ' A script named as a test (test-deploy.sh, x-deploy.test.mjs) needs no proofs.' : ''}`);
  }
  return null;
}
const REVIEW_AGENT = /review|sentinel|simplif/i;
/** The review word leads ("Run one combined review of ..."), or ends the description ("Code quality review"). "Create the product review form" does neither. */
const REVIEW_TASK = /^\W*((run|do|start|launch|test and|a|an|the|one|first|second|final|full|short|quick|combined|independent|pre|merge|security|code|opus)[\s-]+)*(((re-?)?(review|audit)|simplify|simplification|critique|re-?check)\b(?![- ]tools)|(?<=security\s+)(pass|check)\b)/i;
const ENDS_IN_REVIEW = /\b(review|audit)(\W*$|\s+(of|on)\b)/i;
const BUILD_TASK = /^\W*(fix|apply|address|implement|write|add|build|create|update|install|set up|explore|find|correct|resolve|handle)\b/i;
const REVIEW_SKILL = /(^|:)(code-review|review|simplify|security-review|security-audit)$/i;
/** An ID in front ("CART-SHIP: review of ...") says whose work it is, not what is done. */
const taskOf = (description = '') => description.replace(/^\W*[A-Z][\w.]*[-\d][\w.-]*\s*[:,-]?\s*(?=\S)/, '');
function startsReview(tool, t) {
  if (tool === 'Skill') return REVIEW_SKILL.test(t.skill ?? '');
  return REVIEW_AGENT.test(t.subagent_type ?? '') || [t.description ?? '', taskOf(t.description)].some((task) => REVIEW_TASK.test(task)) || (ENDS_IN_REVIEW.test(t.description ?? '') && !BUILD_TASK.test(taskOf(t.description)));
}
/** Reviews cost the most, so they wait for a result worth reviewing, and there are only so many of them for an item. */
function onReview(tool, t, cwd, session) {
  const repo = repoAt(cwd);
  const state = repo && load(repo, session);
  const owner = state?.phase === 'active' && reviewOwner(state, t.description);
  if (!owner?.result) return null;
  const notOne = tool === 'Skill' ? '' : ' If this agent builds or searches and does not review, say that in its description.';
  if (resultMissing(owner)) return deny(`no review before ${owner.id} has shown its result: "${owner.result}". Show it once on real data and record it: scope.mjs prove ${owner.id} result --proof "...".${notOne}`);
  // A skill is not counted itself: the reviewers it starts are. Of reviews that start in the same moment the first lines in the log win.
  const mine = `${reviewKey(state, owner)}${randomUUID()}`;
  let place = reviewsUsed(repo, state, owner);
  if (place < MAX_REVIEWS && tool !== 'Skill') {
    appendFileSync(join(repo.common, REVIEWS), `${mine}\n`);
    place = reviewLines(repo, state, owner).indexOf(mine) - (owner.reviewsFrom ?? 0);
  }
  if (place < MAX_REVIEWS) return null;
  return deny(`${owner.id} has used its ${MAX_REVIEWS} reviews: one combined review and one recheck. Check the last fixes with tests, and give what is left a row in ${ISSUES}. For one more the owner sends: approve more: ${owner.id} reviews.${notOne}`);
}
function hook(input) {
  if (input.hook_event_name === 'UserPromptSubmit') { const repo = repoAt(input.cwd); return repo && onPrompt(repo, input.prompt ?? '', input.session_id); }
  const t = input.tool_input ?? {};
  if (['Bash', 'PowerShell', 'Monitor'].includes(input.tool_name)) return onBash(t.command ?? '', input.cwd, input.session_id, Boolean(input.agent_id));
  if (['Agent', 'Task', 'Skill'].includes(input.tool_name)) return startsReview(input.tool_name, t) ? onReview(input.tool_name, t, input.cwd, input.session_id) : null;
  const file = t.file_path ?? t.notebook_path;
  return file ? onEdit(resolve(input.cwd, file), input.session_id) : null;
}

const [name, ...argv] = process.argv.slice(2);
if (name === 'hook') {
  let out;
  try { out = hook(JSON.parse(readFileSync(0, 'utf8'))); } catch (e) { out = deny(`the check itself failed (${e.message}). Tell the owner; "unlock scope" turns it off.`); }
  if (out) console.log(JSON.stringify(out));
} else {
  try {
    const repo = repoAt(process.cwd()) ?? refuse('Run this inside the project repository.');
    if (!Object.hasOwn(commands, name ?? '')) refuse(`Commands: ${Object.keys(commands).join(', ')}`);
    console.log(commands[name](repo, load(repo), options(argv)));
  } catch (e) {
    console.error(e instanceof Refusal ? `REFUSED: ${e.message}` : e.stack);
    process.exit(1);
  }
}
