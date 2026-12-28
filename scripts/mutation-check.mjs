#!/usr/bin/env node
// Mutation check for Bash and PowerShell scripts, for which there is no standard mutation tool. It makes one
// small change at a time on the given lines and runs the test command against the changed copy. A change the
// tests do not notice is a survivor.
//
//   node scripts/mutation-check.mjs --file <script> --lines 10-40,88 --test "<command with {mutant}>"
//     [--syntax "<command with {mutant}>"|none] [--min-score 100] [--timeout <seconds>] [--list] [--allow-root]
//
// {mutant} is replaced by the path of the changed copy; quote it in the command. Exit 0: the score meets
// --min-score. Exit 1: it does not, or the lines hold no valid mutant. Exit 2: the check could not run.
// Without --syntax a .sh file is checked with bash -n (on Windows that needs a bash which takes Windows paths,
// such as Git Bash). Other files get no check: a mutant that does not parse counts as killed there.
// Not mutated: Bash "=~"; PowerShell "-is", "-isnot" and the case-marked forms ("-cmatch", "-clike", "-ieq" and
// the like; only "-ceq" and "-cne" are). Text inside quotes and in here-documents is mutated like code.
//
// A mutant of a script that deletes or re-owns files can act outside the test fixtures. So the check refuses to
// run as root without --allow-root; use a throwaway container or VM for that. The same holds for an elevated
// Windows session, which is not detected.
//
// A test run that times out has its process group ended (on Windows, its process tree). A process that starts its
// own session can still survive. If the check itself is killed hard, "mutant-*" folders stay in the temp folder.
import { spawn, spawnSync } from 'node:child_process';
import { chmodSync, closeSync, mkdtempSync, openSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join } from 'node:path';

const WINDOWS = process.platform === 'win32';
const PLACEHOLDER = '{mutant}';
const GRACE_MS = 1000; // between SIGTERM and SIGKILL after a timeout
// The path of a copy is put into a shell command, so it may hold nothing a shell could read as anything else.
const PLAIN_PATH = WINDOWS ? /^[A-Za-z0-9._/\\:-]+$/ : /^[A-Za-z0-9._/-]+$/;

class Stop extends Error {}
const stop = (message) => { throw new Stop(message); };

function options(argv) {
  const out = {};
  const named = ['--file', '--lines', '--test', '--syntax', '--min-score', '--timeout'];
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--list') out.list = true;
    else if (argv[i] === '--allow-root') out.allowRoot = true;
    else if (!named.includes(argv[i])) stop(`unknown argument "${argv[i]}"`);
    else if (i + 1 >= argv.length) stop(`${argv[i]} needs a value`);
    else out[argv[i].slice(2)] = argv[++i];
  }
  for (const key of out.list ? ['file', 'lines'] : ['file', 'lines', 'test']) if (!out[key]) stop(`--${key} is required`);
  if (!out.list) for (const key of ['test', 'syntax']) if (out[key] !== undefined && !(key === 'syntax' && out[key] === 'none') && !out[key].includes(PLACEHOLDER)) stop(`--${key} must contain ${PLACEHOLDER}`);
  const minScore = out['min-score'] ?? '100';
  out.minScore = Number(minScore);
  if (!/^\d+(\.\d+)?$/.test(minScore) || out.minScore > 100) stop('--min-score takes a number from 0 to 100');
  if (out.timeout !== undefined && !(Number(out.timeout) > 0)) stop('--timeout takes a number of seconds above 0');
  return out;
}

function lineNumbers(spec, count) {
  const out = new Set();
  for (const part of spec.split(',')) {
    const m = /^(\d+)(?:-(\d+))?$/.exec(part.trim());
    const [from, to] = m ? [Number(m[1]), Number(m[2] ?? m[1])] : [0, 0];
    if (from < 1 || to < from || to > count) stop(`bad line range "${part}" (the file has ${count} lines)`);
    for (let n = from; n <= to; n++) out.add(n);
  }
  return [...out].sort((a, b) => a - b);
}

/** The part of a line before a trailing comment: a "#" after white space or ";", outside quotes. */
function codeOf(line, powershell) {
  let quote = '';
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (c === (powershell ? '`' : '\\') && quote !== "'") i++;
    else if (quote) { if (c === quote) quote = ''; }
    else if (c === '"' || c === "'") quote = c;
    else if (c === '#' && (i === 0 || /[\s;]/.test(line[i - 1]))) return line.slice(0, i);
  }
  return line;
}

/** Which lines are only comment: "#" lines and, in PowerShell, <# ... #> blocks. */
function comments(lines, powershell) {
  let block = false;
  return lines.map((line) => {
    const text = line.replace(/^(\xEF\xBB\xBF)/, '').trim();
    if (block) { if (text.includes('#>')) block = false; return true; }
    if (powershell && text.startsWith('<#')) { block = !text.includes('#>'); return true; }
    return text.startsWith('#');
  });
}

const continues = (code, powershell) => (powershell ? /(`|\||&&|\|\||,|\+|=|-and|-or)$/i : /(\\|\||&&)$/).test(code.trimEnd());

/** True when deleting the whole line removes one statement and leaves the block structure alone. */
function simpleStatement(code, previous, powershell) {
  const text = code.trim();
  if (!text || continues(text, powershell) || continues(previous, powershell)) return false;
  if (/^(if|elif|elseif|else|then|fi|do|done|esac|for|foreach|while|until|case|switch|select|function|filter|try|catch|finally|param|begin|process|end|in)\b/i.test(text)) return false;
  if (/\b(then|do|in|else)$/.test(text) || /;;&?$|;&$/.test(text) || /^[\w:.-]+\s*\(\s*\)/.test(text)) return false;
  // Unbalanced quotes or brackets: a block opener or closer, a case label, or part of a longer statement.
  const bare = text.replace(powershell ? /`./g : /\\./g, '').replace(/"[^"]*"|'[^']*'/g, '');
  if (/["']/.test(bare)) return false;
  return [['(', ')'], ['{', '}'], ['[', ']']].every(([open, close]) => bare.split(open).length === bare.split(close).length);
}

const SWAPS = { '==': '!=', '!=': '==', '&&': '||', '||': '&&', '-eq': '-ne', '-ne': '-eq', '-lt': '-ge', '-ge': '-lt', '-gt': '-le', '-le': '-gt', '-and': '-or', '-or': '-and', '-z': '-n', '-n': '-z', true: 'false', false: 'true',
  '=': '!=', '<': '>', '>': '<', '-match': '-notmatch', '-notmatch': '-match', '-like': '-notlike', '-notlike': '-like', '-contains': '-notcontains', '-notcontains': '-contains', '-in': '-notin', '-notin': '-in', '-ceq': '-cne', '-cne': '-ceq' };
const flip = (found) => SWAPS[found.toLowerCase()];

/** Where the Bash [ ] and [[ ]] tests of a line are. Quoted text is blanked first, so a bracket in it does not count. */
function testSpans(code) {
  const bare = code.replace(/\\.|"(?:\\.|[^"\\])*"|'[^']*'/g, (quoted) => 'x'.repeat(quoted.length));
  return [...bare.matchAll(/(?<![^\s;&|(!])(?:\[\[\s.*?\s\]\]|\[\s.*?\s\])(?=$|[\s;&|)])/g)]
    .map((m) => ({ from: m.index, to: m.index + m[0].length, double: m[0].startsWith('[['), bare }));
}

/** Each rule is a pattern and what a match becomes; null leaves that match alone. */
function rules(powershell, code) {
  const spans = powershell ? [] : testSpans(code);
  const testAt = (at) => spans.find((span) => at >= span.from && at < span.to);
  const comparison = (found, at) => {
    const test = testAt(at);
    if (!test || test.bare[at] !== found || (found !== '=' && !test.double)) return null;
    return flip(found);
  };
  return [
    [/==|!=|&&|\|\|/g, (found, at) => (found === '!=' && testAt(at) ? '=' : flip(found))],
    [/(?<![\w-])-(?:eq|ne|lt|ge|gt|le|and|or)(?![\w-])/gi, flip],
    // -z and -n only where a test starts, so that "echo -n" or "sed -n" stay as they are.
    ...(powershell
      ? [[/(?<![\w-])-(?:match|notmatch|like|notlike|contains|notcontains|in|notin|ceq|cne)(?![\w-])/gi, flip]]
      : [[/(?<=(?:\[\[?|\btest|&&|\|\|)\s+(?:!\s+)?)-[zn](?=\s)/g, flip], [/(?<=\s)[=<>](?=\s)/g, comparison]]),
    [/(?:\$|(?<![\w$.-]))(?:true|false)(?![\w-])/gi, (found) => found.replace(/true|false/i, flip)],
    [/\b(?:return|exit)\s+[01](?![\w.])/gi, (found) => found.replace(/[01]$/, (digit) => (digit === '0' ? '1' : '0'))],
    ...(powershell
      ? [[/(?<![\w-])-not\s*(?=[\s($])/gi, () => ''], [/(?<=(?:^|[\s({\[=;|&,])\s*)!(?!=)\s*(?=[\w($\['"@!-])/g, () => '']]
      : [[/(?<=(?:^|\[\[?|&&|\|\||;|\bif|\bwhile|\buntil|\belif|\btest)\s*)!\s+/g, () => '']]),
  ];
}

/** A line of block keywords and closers only has nothing to mutate, so it is not a gap. */
const onlyBlockWords = (code) => code.replace(/;;|[{});]/g, ' ').split(/\s+/).every((word) => /^(|fi|else|then|do|done|esac)$/.test(word));

/** The mutants of the wanted lines, and the wanted code lines that gave none. */
function mutants(lines, wanted, powershell) {
  const comment = comments(lines, powershell);
  const out = [];
  const bare = [];
  for (const n of wanted) {
    const line = lines[n - 1];
    if (comment[n - 1]) continue;
    const code = codeOf(line.replace(/\r$/, ''), powershell);
    const before = out.length;
    for (const [pattern, change] of rules(powershell, code)) {
      for (const m of code.matchAll(pattern)) {
        const from = m[0];
        const to = change(from, m.index);
        if (to === null) continue;
        const what = to === '' ? `"${from.trim()}${from.endsWith(' ') ? ' ' : ''}" removed` : `"${from}" -> "${to}"`;
        const changed = line.slice(0, m.index) + to + line.slice(m.index + from.length);
        out.push({ line: n, column: m.index + 1, what, lines: lines.with(n - 1, changed) });
      }
    }
    let p = n - 2;
    while (p >= 0 && comment[p]) p--;
    const previous = p >= 0 ? codeOf(lines[p].replace(/\r$/, ''), powershell) : '';
    if (simpleStatement(code, previous, powershell)) out.push({ line: n, column: 0, what: 'line deleted', lines: lines.toSpliced(n - 1, 1) });
    if (out.length === before && !onlyBlockWords(code)) bare.push(n);
  }
  return { all: out, bare };
}

// ---- running ----
const folders = new Set();
let running = null;
function kill(child, signal = 'SIGKILL') {
  if (WINDOWS) spawnSync('taskkill', ['/pid', String(child.pid), '/t', '/f'], { stdio: 'ignore' });
  else try { process.kill(-child.pid, signal); } catch (e) { if (!['ESRCH', 'EPERM'].includes(e.code)) throw e; } // gone already (macOS says EPERM)
}
function remove(dir) {
  try { rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); } catch (e) { console.error(`mutation-check: could not remove ${dir}: ${e.message}`); }
  folders.delete(dir);
}
const removeAll = () => [...folders].forEach(remove);
process.on('exit', removeAll);
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, () => { if (running) kill(running); process.exit(2); });

// The real path, so that a short Windows name (with "~") is written out.
const tempRoot = () => realpathSync.native(tmpdir());
function newFolder() {
  const dir = mkdtempSync(join(tempRoot(), 'mutant-'));
  folders.add(dir);
  return dir;
}

/** Runs a command on a path. Output goes to a file, so that a process left behind cannot hold the check open. */
function execute(command, path, seconds, log) {
  return new Promise((done, failed) => {
    // A temp folder of its own for each run, beside the copy and removed with it.
    const temp = mkdtempSync(join(dirname(path), 'tmp-'));
    const env = { ...process.env, TMPDIR: temp, TMP: temp, TEMP: temp };
    const out = log ? openSync(log, 'w') : 'ignore';
    const child = spawn(command.replaceAll(PLACEHOLDER, () => path), { shell: true, detached: !WINDOWS, env, stdio: ['ignore', out, out] });
    if (log) closeSync(out);
    running = child;
    let timedOut = false;
    let hard;
    const timer = setTimeout(() => {
      timedOut = true;
      kill(child, 'SIGTERM');
      hard = setTimeout(() => kill(child), GRACE_MS);
    }, seconds * 1000);
    child.on('error', (e) => { clearTimeout(timer); failed(new Stop(`cannot start "${command}": ${e.message}`)); });
    child.on('exit', (code) => {
      clearTimeout(timer);
      // What is left of the group is killed; after a timeout it first gets the rest of its time to end.
      const finish = () => {
        clearTimeout(hard);
        if (!WINDOWS) kill(child);
        running = null;
        done({ ok: code === 0 && !timedOut, code, timedOut });
      };
      if (timedOut && !WINDOWS) setTimeout(finish, GRACE_MS);
      else finish();
    });
  });
}

async function main(argv) {
  const o = options(argv);
  if (!o.list && process.getuid?.() === 0 && !o.allowRoot) {
    stop('not run as root: a mutant of a script that deletes or re-owns files can act outside the test fixtures. Use a throwaway container or VM, and give --allow-root there.');
  }
  let source, mode;
  try { source = readFileSync(o.file, 'latin1'); mode = statSync(o.file).mode; } catch (e) { stop(`cannot read ${o.file}: ${e.message}`); }
  // latin1 keeps every byte as it is, byte order mark and line endings included.
  const lines = source.split('\n');
  const count = source.endsWith('\n') ? lines.length - 1 : lines.length;
  const { all, bare } = mutants(lines, lineNumbers(o.lines, count), /\.(ps1|psm1|psd1)$/i.test(o.file));
  const report = () => bare.forEach((n) => console.error(`mutation-check: no mutant on line ${n}`));
  const name = (m) => `line ${m.line}: ${m.what}${m.column ? ` (col ${m.column})` : ''}`;
  if (o.list) {
    for (const m of all) console.log(name(m));
    console.log(`${all.length} mutants`);
    report();
    if (!all.length) console.error('mutation-check: no valid mutant on these lines');
    return all.length ? 0 : 1;
  }

  const write = (text) => {
    const dir = newFolder();
    const path = join(dir, basename(o.file));
    writeFileSync(path, text, 'latin1');
    chmodSync(path, mode);
    return { dir, path };
  };

  const copyPath = join(tempRoot(), 'mutant-XXXXXX', basename(o.file));
  if (!PLAIN_PATH.test(copyPath)) stop(`the copy's path ${JSON.stringify(copyPath)} holds a character a shell could misread; rename the file or set TMPDIR to a plain path`);
  let syntax = o.syntax === 'none' ? undefined : o.syntax;
  if (o.syntax === undefined) {
    if (/\.sh$/i.test(o.file)) syntax = `bash -n "${PLACEHOLDER}"`;
    else console.error('mutation-check: warning: no --syntax check for this file type, so mutants that do not parse will count as killed');
  }
  const base = write(source);
  const log = join(newFolder(), 'log');
  const seconds = o.timeout === undefined ? undefined : Number(o.timeout);
  const started = Date.now();
  for (const [command, what] of [[syntax, '--syntax'], [o.test, '--test']]) {
    if (command === undefined) continue;
    const result = await execute(command, base.path, seconds ?? 3600, log);
    if (!result.ok) {
      process.stderr.write(readFileSync(log, 'utf8').slice(-2000));
      stop(`${what} ${result.timedOut ? 'timed out' : `exited ${result.code}`} on an unchanged copy, so no mutant was run`);
    }
  }
  // Without --timeout: three times what the unchanged copy needed, and at least a minute.
  const limit = seconds ?? Math.max(60, Math.ceil((Date.now() - started) / 1000) * 3);
  remove(base.dir);

  const totals = { killed: 0, survived: 0, invalid: 0 };
  for (const m of all) {
    const copy = write(m.lines.join('\n'));
    let verdict = 'invalid';
    let note = '';
    if (syntax === undefined || (await execute(syntax, copy.path, limit)).ok) {
      const result = await execute(o.test, copy.path, limit);
      verdict = result.ok ? 'survived' : 'killed';
      note = result.timedOut ? ' (timeout)' : '';
    }
    totals[verdict]++;
    console.log(`${name(m)}: ${verdict}${note}`);
    remove(copy.dir);
  }

  const valid = totals.killed + totals.survived;
  const score = valid ? (totals.killed / valid) * 100 : 0;
  // Cut, not rounded, so that a failing score never reads as the minimum.
  const shown = valid ? `${(Math.floor((totals.killed * 1000) / valid) / 10).toFixed(1)}%` : 'none';
  console.log(`mutants ${all.length}, killed ${totals.killed}, survived ${totals.survived}, invalid ${totals.invalid}, score ${shown}`);
  report();
  if (!valid) { console.error('mutation-check: no valid mutant on these lines'); return 1; }
  if (score < o.minScore) { console.error(`mutation-check: score ${shown} (${totals.killed} of ${valid} killed) is below ${o.minScore}%`); return 1; }
  return 0;
}

try {
  process.exitCode = await main(process.argv.slice(2));
} catch (e) {
  console.error(`mutation-check: ${e instanceof Stop ? e.message : e.stack}`);
  process.exitCode = 2;
}
