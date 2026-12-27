'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const root = join(__dirname, '..');
const directory = mkdtempSync(join(tmpdir(), 'drain-workflows-'));
const js = [process.execPath, join(root, 'cmd/moondrain.cjs')];
const native = [resolve(process.argv[2])];
const doc = readFileSync(join(root, 'docs/workflows.md'), 'utf8');
const commands = doc.split(/\r?\n/).filter(line => line.startsWith('moondrain '));

function run([binary, ...entry], args, status = 0) {
  const result = spawnSync(binary, [...entry, ...args], {
    cwd: directory, encoding: 'utf8', timeout: 15000, input: '',
  });
  assert.ifError(result.error);
  assert.equal(result.status, status, result.stderr);
  return (status ? result.stderr : result.stdout).trim().replaceAll('\r\n', '\n');
}

function replay(command, model) {
  return commands.map(line => {
    const args = line.split(' ').slice(1).map(arg => {
      if (arg === 'orders-demo.json') return model;
      if (arg.startsWith('examples/')) return join(root, arg);
      return arg;
    });
    const text = run(command, args);
    return args.includes('--format') ? text : text.split('\n').map(JSON.parse);
  });
}

try {
  assert.equal(commands.length, 9);
  assert.equal(run(native, ['--help']), run(js, ['--help']));
  for (const entry of [native, js]) {
    for (const [flag, value] of [['--threshold', 'abc'], ['--threshold', '1.1'], ['--depth', 'bad'], ['--top', '0']]) {
      assert.ok(run(entry, ['analyze', flag, value], 1).includes(flag));
    }
  }
  const output = replay(js, 'js.json');
  assert.deepEqual(replay(native, 'native.json'), output);
  const [all, top, , valid, matched, explanations, summary, orders, csv] = output;
  assert.match(all, /\t6\tcheckout request <\*> <\*> took <\*> ms/);
  assert.deepEqual(top.split('\n').slice(1), [
    '2\t3\tcheckout request <*> 503 took <*> ms',
    '1\t2\tcheckout request <*> 200 took <*> ms',
  ]);
  assert.equal(valid[0].valid, true);
  assert.equal(matched[1].event, null);
  assert.deepEqual(explanations.map(trace => trace.reason), ['matched', 'no_length_group']);
  assert.equal(summary[0][0].count, 3);
  assert.deepEqual(orders[0].event.parameters.map(p => [p.index, p.value]),
    [[1, '1024'], [4, '8301'], [6, '125']]);
  assert.equal(csv, 'id,count,template\n1,3,"User <*> completed order <*> in <*> ms"');
  console.log('Nine documented commands passed on both CLIs');
} finally {
  rmSync(directory, { recursive: true, force: true });
}
