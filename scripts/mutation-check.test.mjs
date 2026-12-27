// Run: node --test scripts/mutation-check.test.mjs
// The fixtures are small scripts in a temp folder. Their "test commands" are Node one-liners that read the
// mutant's text, so the same cases run on Linux, macOS and Windows without Bash (the cases for the default
// "bash -n" check are skipped on Windows). The fixtures are harmless, so they pass --allow-root.
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, sep } from 'node:path';
import test, { after } from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), 'mutation-check.mjs');
const WINDOWS = process.platform === 'win32';
const ROOT = process.getuid?.() === 0;
const made = [];
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
after(() => made.forEach((dir) => rmSync(dir, { recursive: true, force: true, maxRetries: 3 })));

const SH = [
  '#!/usr/bin/env bash',                    // 1
  '# a comment with == and true',           // 2
  'check() {',                              // 3
  '  if ! [[ -z "$1" ]] && [ 1 -eq 1 ]; then', // 4
  '    return 0',                           // 5
  '  fi',                                   // 6
  '  echo done # exit 0',                   // 7
  '}',                                      // 8
].join('\n');

/** A folder with the fixture script, a checker and its own temp folder, so that left-over copies can be seen. */
function fixture(source = SH, name = 'thing.sh') {
  const dir = mkdtempSync(join(tmpdir(), 'mc-'));
  made.push(dir);
  const temp = join(dir, 'temp');
  mkdirSync(temp);
  const file = join(dir, name);
  writeFileSync(file, source);
  /** A test command that passes only while the mutant's text satisfies `body`, a JS expression over `text`. */
  const checker = (checkName, body) => {
    const path = join(dir, `${checkName}.cjs`);
    writeFileSync(path, `const text = require('fs').readFileSync(process.argv[2], 'utf8');\nprocess.exit((${body}) ? 0 : 1);\n`);
    return `node "${path}" "{mutant}"`;
  };
  const exact = checker('exact', `text === ${JSON.stringify(source)}`);
  const env = { ...process.env, TMPDIR: temp, TEMP: temp, TMP: temp };
  /** The arguments as given, plus --allow-root. */
  const raw = (...args) => {
    const r = spawnSync(process.execPath, [SCRIPT, '--allow-root', ...args], { encoding: 'utf8', env });
    assert.deepEqual(readdirSync(temp), [], 'temp folders are left behind');
    assert.equal(readFileSync(file, 'utf8'), source, 'the original was changed');
    return { code: r.status, out: r.stdout, err: r.stderr };
  };
  /** Like raw, without the default syntax check unless the case asks for one. */
  const run = (...args) => raw(...args, ...(args.includes('--syntax') ? [] : ['--syntax', 'none']));
  /** A Node script in the fixture folder, as a test command. */
  const script = (scriptName, code) => {
    const path = join(dir, `${scriptName}.cjs`);
    writeFileSync(path, `const fs = require('fs');\nconst path = require('path');\nconst text = fs.readFileSync(process.argv[2], 'utf8');\n${code}\n`);
    return `node "${path}" "{mutant}"`;
  };
  return { dir, temp, env, file, exact, checker, script, run, raw };
}

test('every mutant killed: exit 0 and a full score', () => {
  const f = fixture();
  const r = f.run('--file', f.file, '--lines', '1-8', '--test', f.exact);
  assert.equal(r.code, 0, r.out + r.err);
  assert.match(r.out, /score 100\.0%/);
  assert.match(r.out, /survived 0/);
});

test('a survivor is named and gives exit 1; a lower --min-score accepts it', () => {
  const f = fixture();
  const weak = f.checker('weak', `text.includes('return 0')`);
  const r = f.run('--file', f.file, '--lines', '4-5', '--test', weak);
  assert.equal(r.code, 1, r.out + r.err);
  assert.match(r.out, /line 4.*"-eq" -> "-ne".*survived/);
  assert.match(r.out, /line 5.*"return 0" -> "return 1".*killed/);
  assert.equal(f.run('--file', f.file, '--lines', '4-5', '--test', weak, '--min-score', '10').code, 0);
});

test('--list prints the mutants and runs nothing', () => {
  const f = fixture();
  const r = f.run('--file', f.file, '--lines', '1-8', '--list', '--test', 'exit 9 {mutant}');
  assert.equal(r.code, 0, r.err);
  for (const change of ['"! " removed', '"-z" -> "-n"', '"&&" -> "||"', '"-eq" -> "-ne"', '"return 0" -> "return 1"']) assert.ok(r.out.includes(change), `${change}\n${r.out}`);
  assert.match(r.out, /line 7: line deleted/);
  assert.doesNotMatch(r.out, /line (1|2|3|6|8)\b/, 'comments, the function header and block closers are left alone');
  assert.doesNotMatch(r.out, /line 4: line deleted/);
  assert.doesNotMatch(r.out, /line 7.*"exit 0"/, 'a trailing comment is not code');
});

test('PowerShell flips, block comments and CRLF', () => {
  const source = ['<#', '  $true -and $false', '#>', '$ok = -not $true -and ($a -lt 1 -or $b -gt 2)', 'if ($ok) {', '    exit 1', '}', ''].join('\r\n');
  const f = fixture(source, 'thing.ps1');
  const r = f.run('--file', f.file, '--lines', '1-7', '--list');
  assert.equal(r.code, 0, r.err);
  for (const change of ['"-not " removed', '"$true" -> "$false"', '"-and" -> "-or"', '"-lt" -> "-ge"', '"-or" -> "-and"', '"-gt" -> "-le"', '"exit 1" -> "exit 0"']) assert.ok(r.out.includes(change), `${change}\n${r.out}`);
  assert.doesNotMatch(r.out, /line [1235 7]:/);
  assert.equal(f.run('--file', f.file, '--lines', '4-6', '--test', f.exact).code, 0, 'the unchanged copy keeps its line endings');
});

test('a test command that fails on the unchanged copy stops with exit 2', () => {
  const f = fixture();
  const r = f.run('--file', f.file, '--lines', '4', '--test', f.checker('never', 'false'));
  assert.equal(r.code, 2);
  assert.match(r.err, /unchanged copy/);
  assert.doesNotMatch(r.out, /killed/);
});

test('a range with nothing to mutate is exit 1, with a reason', () => {
  const f = fixture();
  const r = f.run('--file', f.file, '--lines', '1-3', '--test', f.exact);
  assert.equal(r.code, 1);
  assert.match(r.err, /no valid mutant/);
});

test('wrong usage, an unreadable file and a bad range are exit 2, with a reason', () => {
  const f = fixture();
  const good = ['--file', f.file, '--lines', '4', '--test', f.exact];
  const cases = [
    ['--lines', '4', '--test', f.exact],
    ['--file', f.file, '--lines', '4'],
    ['--file', f.file, '--test', f.exact],
    ['--file', join(f.dir, 'absent.sh'), '--lines', '4', '--test', f.exact],
    ...['x', '0', '9-2', '4-', '999', '4,,5'].map((lines) => ['--file', f.file, '--lines', lines, '--test', f.exact]),
    ['--file', f.file, '--lines', '4', '--test', 'node -v'], // no {mutant}: the original would be tested
    [...good, '--syntax', 'node -v'],
    [...good, '--min-score', '101'],
    [...good, '--timeout', '0'],
    [...good, '--bogus'],
  ];
  for (const args of cases) {
    const r = f.run(...args);
    assert.equal(r.code, 2, `${args.join(' ')}\n${r.out}${r.err}`);
    assert.match(r.err, /mutation-check:/);
  }
});

test('--list runs nothing, so it is not refused as root', () => {
  const f = fixture();
  const r = spawnSync(process.execPath, [SCRIPT, '--file', f.file, '--lines', '5', '--list'], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stdout + r.stderr);
  assert.match(r.stdout, /2 mutants/);
});

test('block keywords and closers are not reported as lines without a mutant; other gaps are', () => {
  const closers = ['fi', '  else', 'then', 'do', 'done', 'esac', '  ;;', '{', '}', ')', '} else {', 'done;', 'fi # done'];
  const gaps = ['while read -r x; do', 'case $x in', 'done < "$f"', 'dodo() {'];
  const f = fixture([...closers, ...gaps].join('\n'));
  const r = f.run('--file', f.file, '--lines', `1-${closers.length + gaps.length}`, '--list');
  const reported = [...r.err.matchAll(/no mutant on line (\d+)/g)].map((m) => Number(m[1]));
  assert.deepEqual(reported, gaps.map((_, i) => closers.length + i + 1), r.out + r.err);
});

test('each mutant is a copy with the same name and mode and exactly the one edit', () => {
  const f = fixture();
  chmodSync(f.file, 0o750);
  const record = join(f.dir, 'record.jsonl');
  const test = f.script('record', `fs.appendFileSync(${JSON.stringify(record)}, JSON.stringify({ name: path.basename(process.argv[2]), mode: fs.statSync(process.argv[2]).mode & 0o777, text }) + '\\n');\nprocess.exit(text === ${JSON.stringify(SH)} ? 0 : 1);`);
  const r = f.run('--file', f.file, '--lines', '4-5', '--test', test);
  assert.equal(r.code, 0, r.out + r.err);
  const edit = (n, to) => { const lines = SH.split('\n'); if (to === null) lines.splice(n - 1, 1); else lines[n - 1] = to; return lines.join('\n'); };
  const expected = [
    SH,
    edit(4, '  if ! [[ -z "$1" ]] || [ 1 -eq 1 ]; then'),
    edit(4, '  if ! [[ -z "$1" ]] && [ 1 -ne 1 ]; then'),
    edit(4, '  if ! [[ -n "$1" ]] && [ 1 -eq 1 ]; then'),
    edit(4, '  if [[ -z "$1" ]] && [ 1 -eq 1 ]; then'),
    edit(5, '    return 1'),
    edit(5, null),
  ];
  const seen = readFileSync(record, 'utf8').trim().split('\n').map((line) => JSON.parse(line));
  assert.deepEqual(seen.map((s) => s.text).sort(), expected.sort());
  for (const s of seen) {
    assert.equal(s.name, 'thing.sh');
    if (!WINDOWS) assert.equal(s.mode, statSync(f.file).mode & 0o777);
  }
});

test('Bash test operators: = and != inside [ ] and [[ ]], < and > inside [[ ]] only', () => {
  const source = [
    '[ "$a" = b ] && x',          // 1
    '[[ $a != b ]] && x',         // 2
    '[[ $a < $b ]] && x',         // 3
    '[[ $a > $b ]] && x',         // 4
    '[ "$a" != "b = c" ] && x',   // 5
    'echo a > b < c = d',         // 6
    '(( n = 1, m != 2 ))',        // 7
    'while read -r x; do',        // 8
    '',                           // 9
    '# = != <',                   // 10
  ].join('\n');
  const f = fixture(source);
  const r = f.run('--file', f.file, '--lines', '1-10', '--list');
  assert.equal(r.code, 0, r.err);
  for (const change of ['line 1: "=" -> "!="', 'line 2: "!=" -> "="', 'line 3: "<" -> ">"', 'line 4: ">" -> "<"', 'line 5: "!=" -> "="', 'line 7: "!=" -> "=="']) assert.ok(r.out.includes(change), `${change}\n${r.out}`);
  assert.doesNotMatch(r.out, /line 5: "=" ->/, 'a "=" inside quotes is not the operator');
  assert.doesNotMatch(r.out, /line 6: "[<>=]"/);
  assert.doesNotMatch(r.out, /line 7: "=" ->/);
  assert.match(r.err, /no mutant on line 8\b/);
  assert.doesNotMatch(r.err, /no mutant on line (1|6|9|10)\b/, 'mutated, blank and comment lines are not reported');
  const ran = f.run('--file', f.file, '--lines', '1-10', '--test', f.exact);
  assert.match(ran.err, /no mutant on line 8\b/, 'a run reports them too');
});

test('PowerShell comparison operators and a leading "!"', () => {
  const ops = ['match', 'notmatch', 'like', 'notlike', 'contains', 'notcontains', 'in', 'notin', 'ceq', 'cne'];
  const source = [...ops.map((op) => `$r = $a -${op} $b`), 'if (!$ok) {', '$r = $x -and !(Test-Path $p)', 'Write-Host "Done! go"'].join('\n');
  const f = fixture(source, 'thing.ps1');
  const r = f.run('--file', f.file, '--lines', '1-13', '--list');
  assert.equal(r.code, 0, r.err);
  const pairs = [['match', 'notmatch'], ['like', 'notlike'], ['contains', 'notcontains'], ['in', 'notin'], ['ceq', 'cne']].flatMap(([a, b]) => [[a, b], [b, a]]);
  for (const [from, to] of pairs) {
    const change = `line ${ops.indexOf(from) + 1}: "-${from}" -> "-${to}"`;
    assert.ok(r.out.includes(change), `${change}\n${r.out}`);
  }
  for (const n of [11, 12]) assert.ok(r.out.includes(`line ${n}: "!" removed`), r.out);
  assert.doesNotMatch(r.out, /line 13: "!"/);
});

test('a .sh file is checked with "bash -n" by default; --syntax none turns that off', { skip: WINDOWS && 'needs bash' }, () => {
  const f = fixture('f() {\n  echo a\n}\n'); // without line 2 the function body is empty, which does not parse
  const checked = f.raw('--file', f.file, '--lines', '2', '--test', f.exact);
  assert.equal(checked.code, 1, checked.out + checked.err);
  assert.match(checked.out, /line deleted: invalid/);
  assert.doesNotMatch(checked.err, /do not parse/);
  const off = f.raw('--file', f.file, '--lines', '2', '--test', f.exact, '--syntax', 'none');
  assert.equal(off.code, 0, off.out + off.err);
  assert.match(off.out, /line deleted: killed/);
});

test('another file type without --syntax is warned about once', () => {
  const f = fixture('exit 1\nexit 0\n', 'thing.ps1');
  const r = f.raw('--file', f.file, '--lines', '1-2', '--test', f.exact);
  assert.equal(r.code, 0, r.out + r.err);
  assert.equal(r.err.match(/do not parse will count as killed/g)?.length, 1, r.err);
  assert.doesNotMatch(f.run('--file', f.file, '--lines', '1', '--test', f.exact).err, /do not parse/);
});

test('each test run has its own temp folder inside the tool folder, removed with it', () => {
  const f = fixture();
  const record = join(f.dir, 'temps');
  const test = f.script('temps', `const temp = process.env.TMPDIR;\nfs.writeFileSync(path.join(temp, 'left-over'), 'x');\nfs.appendFileSync(${JSON.stringify(record)}, [temp, process.env.TMP, process.env.TEMP].join('|') + '\\n');\nprocess.exit(text === ${JSON.stringify(SH)} ? 0 : 1);`);
  assert.equal(f.run('--file', f.file, '--lines', '5', '--test', test).code, 0);
  const rows = readFileSync(record, 'utf8').trim().split('\n').map((row) => row.split('|'));
  assert.equal(rows.length, 3);
  assert.equal(new Set(rows.map((row) => row[0])).size, 3, 'a temp folder is shared between runs');
  for (const [a, b, c] of rows) {
    assert.ok(a === b && b === c, `${a} ${b} ${c}`);
    assert.ok(a.startsWith(join(realpathSync.native(f.temp), 'mutant-')) && a.split(sep).length > f.temp.split(sep).length + 1, a);
    assert.equal(existsSync(a), false);
  }
});

test('a timeout asks the process group to end before killing it, and takes its children', { skip: WINDOWS && 'POSIX signals' }, async () => {
  const f = fixture();
  const asked = join(f.dir, 'asked');
  const pid = join(f.dir, 'pid');
  const test = f.script('group', `if (text === ${JSON.stringify(SH)}) process.exit(0);
const child = require('child_process').spawn(process.execPath, ['-e', 'process.on("SIGTERM", () => {}); setTimeout(() => {}, 60000)'], { stdio: 'ignore' });
fs.writeFileSync(${JSON.stringify(pid)}, String(child.pid));
process.on('SIGTERM', () => { fs.writeFileSync(${JSON.stringify(asked)}, 'x'); process.exit(1); });
setTimeout(() => {}, 60000);`);
  const r = f.run('--file', f.file, '--lines', '5', '--test', test, '--timeout', '10');
  assert.equal(r.code, 0, r.out + r.err);
  assert.match(r.out, /killed \(timeout\)/);
  assert.equal(existsSync(asked), true, 'no SIGTERM came first');
  const child = Number(readFileSync(pid, 'utf8'));
  // A killed process that nobody has reaped yet (no init in a container) still takes signal 0, so read its state.
  const alive = () => {
    try {
      if (process.platform !== 'linux') return process.kill(child, 0);
      const stat = readFileSync(`/proc/${child}/stat`, 'utf8');
      return !/^ [ZX]/.test(stat.slice(stat.lastIndexOf(')') + 1));
    } catch { return false; }
  };
  for (let i = 0; i < 50 && alive(); i++) await sleep(100);
  assert.equal(alive(), false, 'a child in the same group survived');
});

test('SIGTERM during a run: exit 2 and no temp folder left', { skip: WINDOWS && 'POSIX signals' }, async () => {
  const f = fixture();
  const running = join(f.dir, 'running');
  const test = f.script('slow', `if (text !== ${JSON.stringify(SH)}) { fs.writeFileSync(${JSON.stringify(running)}, 'x'); setTimeout(() => {}, 60000); }`);
  const tool = spawn(process.execPath, [SCRIPT, '--allow-root', '--file', f.file, '--lines', '5', '--test', test, '--syntax', 'none'], { env: f.env, stdio: 'ignore' });
  const ended = new Promise((done) => tool.on('exit', (code) => done(code)));
  for (let i = 0; i < 200 && !existsSync(running); i++) await sleep(100);
  assert.equal(existsSync(running), true, 'no mutant started');
  tool.kill('SIGTERM');
  assert.equal(await ended, 2);
  assert.deepEqual(readdirSync(f.temp), []);
});

test('a name or temp path that a shell could read as more than a path is exit 2', () => {
  for (const name of ['a b.sh', 'a;b.sh', 'a$b.sh', "a'b.sh", 'a&b.sh']) {
    const f = fixture(SH, name);
    const r = f.run('--file', f.file, '--lines', '5', '--test', f.exact);
    assert.equal(r.code, 2, `${name}\n${r.out}${r.err}`);
    assert.match(r.err, /mutation-check: .*character/);
    assert.doesNotMatch(r.out, /killed/);
  }
  const f = fixture();
  const spaced = join(f.dir, 'te mp');
  mkdirSync(spaced);
  const r = spawnSync(process.execPath, [SCRIPT, '--allow-root', '--file', f.file, '--lines', '5', '--test', f.exact, '--syntax', 'none'], { encoding: 'utf8', env: { ...f.env, TMPDIR: spaced, TEMP: spaced, TMP: spaced } });
  assert.equal(r.status, 2, r.stdout + r.stderr);
  assert.match(r.stderr, /character/);
  assert.deepEqual(readdirSync(spaced), []);
});

test('--min-score is a plain number up to 100, and a failing score is not rounded up to it', () => {
  const f = fixture('a && true\n');
  for (const bad of ['1e1', '0x10', ' 50', '50 ', '+5', '.5', '5.', '100.5', 'ten']) {
    const r = f.run('--file', f.file, '--lines', '1', '--test', f.exact, '--min-score', bad);
    assert.equal(r.code, 2, `"${bad}"\n${r.out}${r.err}`);
    assert.match(r.err, /--min-score/);
  }
  // Three mutants, two killed: 66.66...%.
  const two = f.checker('two', `text === 'a && true\\n' || text === ''`);
  const r = f.run('--file', f.file, '--lines', '1', '--test', two, '--min-score', '66.7');
  assert.equal(r.code, 1, r.out + r.err);
  assert.match(r.out, /killed 2, survived 1, invalid 0, score 66\.6%/);
  assert.match(r.err, /score 66\.6% \(2 of 3 killed\) is below 66\.7%/);
});

// Ways to make a folder that rmSync cannot remove. Which one works depends on the account and the file system:
// root ignores write protection unless it lacks that capability, and chattr needs one of its own.
const PROTECT = {
  chattr: { on: (sub) => spawnSync('chattr', ['+i', join(sub, 'f')]), off: (sub) => spawnSync('chattr', ['-i', join(sub, 'f')]) },
  chmod: { on: (sub) => chmodSync(sub, 0o500), off: (sub) => chmodSync(sub, 0o700) },
};
/** The first way that really stops a removal here, found by trying it; a tool may report success and do nothing. */
function protection(dir) {
  return Object.keys(PROTECT).find((way) => {
    const probe = join(dir, `probe-${way}`);
    const sub = join(probe, 'sub');
    mkdirSync(sub, { recursive: true });
    writeFileSync(join(sub, 'f'), 'x');
    PROTECT[way].on(sub);
    try { rmSync(probe, { recursive: true, force: true }); return false; } catch { PROTECT[way].off(sub); return true; }
  });
}

test('a folder that cannot be removed is named, and the run goes on', { skip: WINDOWS && 'POSIX permissions' }, (t) => {
  const f = fixture();
  const way = protection(f.dir);
  if (!way) return t.skip('neither chattr +i nor chmod can make a folder unremovable here');
  const stuck = join(f.dir, 'stuck');
  const test = f.script('stuck', `const sub = path.join(process.env.TMPDIR || '', 'sub');
if (text !== ${JSON.stringify(SH)} && !fs.existsSync(${JSON.stringify(stuck)})) {
  fs.mkdirSync(sub);
  fs.writeFileSync(path.join(sub, 'f'), 'x');
  ${way === 'chattr' ? "require('child_process').execFileSync('chattr', ['+i', path.join(sub, 'f')]);" : 'fs.chmodSync(sub, 0o500);'}
  fs.writeFileSync(${JSON.stringify(stuck)}, sub);
}
process.exit(text === ${JSON.stringify(SH)} ? 0 : 1);`);
  try {
    const r = spawnSync(process.execPath, [SCRIPT, '--allow-root', '--file', f.file, '--lines', '5', '--test', test, '--syntax', 'none'], { encoding: 'utf8', env: f.env });
    assert.equal(r.status, 0, r.stdout + r.stderr);
    assert.match(r.stderr, /could not remove .*mutant-/);
    assert.match(r.stdout, /mutants 2, killed 2/);
  } finally {
    if (existsSync(stuck)) PROTECT[way].off(readFileSync(stuck, 'utf8'));
  }
});

test('--syntax discards invalid mutants, and they do not count', () => {
  const f = fixture();
  const syntax = f.checker('syntax', `!text.includes('return 1')`);
  const r = f.run('--file', f.file, '--lines', '5', '--test', f.exact, '--syntax', syntax);
  assert.equal(r.code, 0, r.out + r.err);
  assert.match(r.out, /"return 0" -> "return 1".*invalid/);
  assert.match(r.out, /invalid 1/);
  const all = f.run('--file', f.file, '--lines', '5', '--test', f.exact, '--syntax', f.checker('only', `text === ${JSON.stringify(SH)}`));
  assert.equal(all.code, 1);
  assert.match(all.err, /no valid mutant/);
  const broken = f.run('--file', f.file, '--lines', '5', '--test', f.exact, '--syntax', f.checker('nothing', 'false'));
  assert.equal(broken.code, 2, 'a syntax check that rejects the original is a usage error');
});

test('a mutant that hangs the test command counts as killed', () => {
  const f = fixture();
  const path = join(f.dir, 'hang.cjs');
  writeFileSync(path, `const text = require('fs').readFileSync(process.argv[2], 'utf8');\nif (!text.includes('return 0')) setTimeout(() => {}, 60000);\n`);
  const started = Date.now();
  const r = f.run('--file', f.file, '--lines', '5', '--test', `node "${path}" "{mutant}"`, '--timeout', '10');
  assert.equal(r.code, 0, r.out + r.err);
  assert.match(r.out, /killed \(timeout\)/);
  assert.ok(Date.now() - started < 90_000);
});

test('running as root is refused unless --allow-root is given', { skip: process.getuid?.() !== 0 && 'needs root' }, () => {
  const f = fixture();
  const r = spawnSync(process.execPath, [SCRIPT, '--file', f.file, '--lines', '5', '--test', f.exact], { encoding: 'utf8' });
  assert.equal(r.status, 2, r.stdout + r.stderr);
  assert.match(r.stderr, /as root.*--allow-root/s);
  assert.doesNotMatch(r.stdout, /killed|survived/);
});
