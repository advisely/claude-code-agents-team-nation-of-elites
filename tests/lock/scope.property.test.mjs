// Property tests for the scope lock, run as a black box like scope.test.mjs.
// Run: node --test tests/lock/scope.property.test.mjs   (FC_SEED=<n> tries other inputs)
// Every hook call is a process, and Stryker runs this file for each mutant. So the calls are asynchronous and the
// tests, each with its own fixture, run side by side.
import assert from 'node:assert/strict';
import { execFile, execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import * as fc from 'fast-check';

// Relative to this file, so that a sandbox copy of the repository (Stryker) tests its own copy of the script.
const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'skills', 'release-cycle', 'scripts', 'scope.mjs');
const RUNS = { numRuns: 50, seed: Number(process.env.FC_SEED ?? 20261227) };

const made = [];
after(() => made.forEach((dir) => rmSync(dir, { recursive: true, force: true, maxRetries: 3 })));
function fixture() {
  const dir = mkdtempSync(join(tmpdir(), 'scope-prop-'));
  made.push(dir);
  const git = (...a) => execFileSync('git', a, { cwd: dir, stdio: 'ignore' });
  const put = (f, text) => { mkdirSync(dirname(join(dir, f)), { recursive: true }); writeFileSync(join(dir, f), text); };
  git('init', '-q', '-b', 'main'); git('config', 'user.email', 't@example.com'); git('config', 'user.name', 't');
  put('roadmap.md', '# Roadmap\n| Status | Item |\n| --- | --- |\n| QUEUED | **CART-SHIP**: shipping fee |\n');
  put('src/cart.js', '1');
  git('add', '-A'); git('commit', '-qm', 'init');
  // lock and start refuse without a hook, so leave the mark a hook would leave.
  const run = (...a) => { writeFileSync(join(dir, '.git/release-scope-hook.json'), JSON.stringify({ main: Date.now() })); const r = spawnSync('node', [SCRIPT, ...a], { cwd: dir, encoding: 'utf8' }); assert.equal(r.status, 0, r.stdout + r.stderr); };
  const hook = async (input) => {
    const r = await new Promise((done) => {
      const child = execFile('node', [SCRIPT, 'hook'], { cwd: dir, encoding: 'utf8' }, (error, stdout, stderr) => done({ status: error ? error.code : 0, stdout, stderr }));
      child.stdin.end(JSON.stringify({ cwd: dir, session_id: 's1', hook_event_name: 'PreToolUse', ...input }));
    });
    assert.equal(r.status, 0, r.stderr);
    const out = r.stdout ? JSON.parse(r.stdout).hookSpecificOutput : {};
    return out.permissionDecisionReason ?? out.additionalContext ?? null;
  };
  const state = join(dir, '.git', 'release-scope.json');
  /** What one "approve scope:" line leaves approved, starting from no state. */
  const approve = async (line) => {
    rmSync(state, { force: true });
    const told = await hook({ hook_event_name: 'UserPromptSubmit', prompt: `approve scope: ${line}` });
    return { told, approved: existsSync(state) ? JSON.parse(readFileSync(state, 'utf8')).approved : [] };
  };
  return { dir, run, hook, approve };
}

const UPPER = [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'];
const text = (chars, minLength, maxLength) => fc.string({ unit: fc.constantFrom(...chars), minLength, maxLength });
// A sound ID: a capital first, then a dash or a digit somewhere, ending in a letter or digit.
const id = fc.tuple(fc.constantFrom(...UPPER), text(UPPER, 0, 4), fc.constantFrom('-', '-', '.', '_', ''), fc.nat(999), fc.constantFrom('', '-B', '.2', '-RC1'))
  .map(([first, more, mark, number, tail]) => `${first}${more}${mark}${number}${tail}`);
const ids = fc.uniqueArray(id, { minLength: 1, maxLength: 5, selector: (s) => s.toLowerCase() });

describe('scope lock properties', { concurrency: true }, () => {
  test('a plain list of sound IDs approves exactly those IDs', async () => {
    const f = fixture();
    await fc.assert(fc.asyncProperty(ids, fc.constantFrom(', ', ',', ' ,  '), fc.constantFrom('', '.', '!'), async (list, comma, end) => {
      const { told, approved } = await f.approve(list.join(comma) + end);
      assert.deepEqual(approved, list.map((s) => s.toLowerCase()), told);
    }), RUNS);
  });

  // One word for every entry of the script's REFUSAL list, and more than one where an entry has several endings.
  const REFUSING = ['no', 'not', 'never', 'none', 'nothing', 'neither', 'nor', 'but', 'bar', 'barring', 'except', 'excepting', 'excluding', 'without', 'unless',
    'until', 'minus', 'instead', 'rejected', 'refuse', 'decline', 'veto', 'deny', 'denies', 'denied', 'skip', 'omit', 'ignore', 'forget', 'hold', 'wait',
    'later', 'pause', 'defer', 'postpone', 'cancel', 'drop', 'remove', 'scrap', 'avoid', 'dont', "don't", 'isn’t', 'other than', 'apart from', 'aside from',
    'save for', 'leave out'];
  const lower = (items) => [...new Set(items.map((s) => s.toLowerCase()))];

  // Both shapes approve with a harmless word in the same place (the control below), so only the word can void them.
  // A free title, with no ID beside it that would void it anyway:
  const inTitle = (word) => `darker ${word} theme`;
  // Words after an ID and its mark that would otherwise approve it:
  const afterId = (word, other) => `${other} - yes ${word}`;
  const dressed = fc.tuple(fc.boolean(), fc.constantFrom('', '*', '_', '**'));
  const dress = (word, [shout, mark]) => `${mark}${shout ? word.toUpperCase() : word}${mark}`;

  test('every refusing word approves nothing where the word alone decides', async () => {
    const LANES = 4; // words are checked side by side, each lane in its own repository
    await Promise.all(Array.from({ length: LANES }, async (_, lane) => {
      const f = fixture();
      for (let at = lane; at < REFUSING.length; at += LANES) {
        const word = REFUSING[at];
        // Once per word, with its own seed so that the IDs, case and marks differ from word to word.
        await fc.assert(fc.asyncProperty(ids, id, dressed, async (list, other, look) => {
          const lines = [inTitle(dress(word, look))];
          // "leave" is a doubting word too, so after an ID "leave out" would be refused without the refusal list.
          if (word !== 'leave out') lines.push([...list, afterId(dress(word, look), other)].join(', '));
          for (const line of lines) {
            const { told, approved } = await f.approve(line);
            assert.deepEqual(approved, [], `${line}\n${told}`);
            assert.match(told, /approved NOTHING/, line);
          }
        }), { ...RUNS, seed: RUNS.seed + at, numRuns: 1 });
      }
    }));
  });

  test('control: a neutral word in the same places approves', async () => {
    const f = fixture();
    await fc.assert(fc.asyncProperty(ids, id, dressed, async (list, other, look) => {
      const word = dress('blue', look);
      const title = await f.approve(inTitle(word));
      assert.deepEqual(title.approved, lower([inTitle(word)]), title.told);
      const piece = afterId(word, other);
      const marked = await f.approve([...list, piece].join(', '));
      assert.deepEqual(marked.approved, lower([...list, other, piece]), marked.told);
    }), { ...RUNS, numRuns: 10 });
  });

  test('the edit guard allows every path inside the locked globs and denies every path outside them', async () => {
    const f = fixture();
    f.run('lock', '--roadmap', 'roadmap.md', '--item', 'CART-SHIP=fee', '--result', 'CART-SHIP=a shopper sees the shipping fee');
    f.run('start', 'CART-SHIP', '--paths', 'src/cart.js,test/**,lib/*.js,docs/**/*.md');
    // The same globs, written a second way, plus the two files that are always open to a cycle.
    const inside = (parts) => {
      const path = parts.join('/');
      return ['src/cart.js', 'roadmap.md', 'KNOWN_ISSUES.md'].includes(path)
        || (parts.length > 1 && parts[0] === 'test')
        || (parts.length === 2 && parts[0] === 'lib' && parts[1].endsWith('.js'))
        || (parts.length > 1 && parts[0] === 'docs' && parts.at(-1).endsWith('.md'));
    };
    // Lower-case look-alikes only, so that a case-blind file system cannot merge two of them.
    const folder = fc.constantFrom('src', 'test', 'lib', 'docs', 'srcx', 'tests', 'lib2', 'a', 'b+c', '(d)', '.cfg');
    const file = fc.constantFrom('cart.js', 'cart.jsx', 'cart_js', 'x.js', 'x.md', 'x.mdx', 'xmd', 'roadmap.md', 'KNOWN_ISSUES.md', 'test', 'lib', 'docs');
    const folders = fc.array(folder, { maxLength: 3 });
    const path = fc.tuple(folders, file).map(([more, name]) => [...more, name]);
    const near = fc.oneof(path, fc.tuple(folder, file).map(([top, name]) => [top, name]));
    // Paths made to fall inside each glob, so that every glob has allowed paths, and paths outside all of them.
    const under = (top, name) => fc.tuple(folders, name).map(([more, last]) => [top, ...more, last]);
    const classes = {
      'src/cart.js': fc.constant(['src', 'cart.js']),
      'test/**': under('test', file),
      'lib/*.js': fc.constantFrom('cart.js', 'x.js').map((name) => ['lib', name]),
      'docs/**/*.md': under('docs', fc.constantFrom('x.md', 'roadmap.md', 'KNOWN_ISSUES.md')),
      'roadmap.md': fc.constant(['roadmap.md']),
      'KNOWN_ISSUES.md': fc.constant(['KNOWN_ISSUES.md']),
      outside: near.filter((parts) => !inside(parts)),
    };
    const tagged = fc.oneof(...Object.entries(classes).map(([name, paths]) => paths.map((parts) => ({ name, parts }))));
    const hit = new Set();
    await fc.assert(fc.asyncProperty(tagged, async ({ name, parts }) => {
      const rel = parts.join('/');
      hit.add(name);
      assert.equal(inside(parts), name !== 'outside', `${name}: ${rel}`);
      const said = await f.hook({ tool_name: 'Edit', tool_input: { file_path: join(f.dir, ...parts) } });
      if (name !== 'outside') assert.equal(said, null, rel);
      // The whole opening of the out-of-scope refusal: "the check itself failed" must not pass for a denial.
      else assert.ok(said?.startsWith(`Scope lock: ${rel} is not part of CART-SHIP. Undo or unstage them, `), `${rel}: ${said}`);
    }), { ...RUNS, numRuns: 100 });
    assert.deepEqual([...hit].sort(), Object.keys(classes).sort(), 'a class of paths was never generated');
  });

  // The words of the script's WRAPPER list, some with the arguments they usually carry.
  const wrapper = fc.constantFrom('sudo', 'sudo -E', 'sudo -u bob', 'exec', 'nohup', 'time', 'time -p', 'timeout 60', 'timeout -k 5 60', 'env', 'env -i A=1', 'bash', 'sh', 'zsh', 'dash',
    'command', 'eval', 'xargs', 'xargs -n 1', 'powershell', 'pwsh', 'cmd /c', 'wsl', 'iex', 'invoke-expression', '/usr/bin/sudo');
  const separator = fc.constantFrom(' && ', '; ', '&&', ';', ' ; ', ' || ', '||', ' | ', '|', ' & ', '&', '\n');
  const harmless = fc.constantFrom('echo ok', 'true', 'npm test', 'git status', 'sudo ls', 'cd .');

  test('git commit and git push are checked behind any mix of wrapper words and separators', async () => {
    const f = fixture(); // nothing is locked, so every command the guard checks is refused
    const guarded = fc.tuple(fc.array(wrapper, { maxLength: 3 }), fc.constantFrom('git commit -m x', 'git push', 'git push origin main'), fc.constantFrom('', 'bash -c ', 'pwsh -Command '))
      .map(([wrappers, command, quoting]) => (quoting ? `${quoting}"${[...wrappers, command].join(' ')}"` : [...wrappers, command].join(' ')));
    const plain = fc.array(harmless, { maxLength: 2 });
    await fc.assert(fc.asyncProperty(plain, guarded, plain, separator, separator, async (before, command, afterwards, first, second) => {
      const line = [before.join(first), command, afterwards.join(second)].filter(Boolean).join(first);
      assert.match(await f.hook({ tool_name: 'Bash', tool_input: { command: line } }) ?? `NOT CHECKED: ${line}`, /no scope is locked/);
    }), RUNS);
  });

  test('control: the harmless commands alone are not refused', async () => {
    const f = fixture();
    await fc.assert(fc.asyncProperty(fc.array(harmless, { minLength: 1, maxLength: 4 }), separator, async (commands, between) => {
      const line = commands.join(between);
      assert.equal(await f.hook({ tool_name: 'Bash', tool_input: { command: line } }), null, line);
    }), RUNS);
  });
});
