'use strict';
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const binary = resolve(process.argv[2]);
const tag = process.argv[3] ?? 'v' + readFileSync(join(__dirname, '../moon.mod'), 'utf8')
  .match(/^version\s*=\s*"([^"]+)"/m)[1];
assert.match(tag, /^v\d+\.\d+\.\d+$/);
const orders = join(__dirname, '../examples/orders.log');
const incoming = join(__dirname, '../examples/next-release.log');
const dir = mkdtempSync(join(tmpdir(), 'moondrain-release-'));
const model = join(dir, 'orders.json');
const run = (args, input = '') => execFileSync(binary, args, {
  cwd: dir, encoding: 'utf8', input, timeout: 15000,
}).trim();
const read = command => run([command, '--input', incoming, '--model', model])
  .split(/\r?\n/).map(JSON.parse);

try {
  assert.equal(run(['--version']), 'moondrain ' + tag.slice(1));
  const cluster = { id: 1, template: 'User <*> completed order <*> in <*> ms', count: 3 };
  assert.deepEqual(JSON.parse(run(['train', '--input', orders, '--model', model])), [cluster]);
  const before = readFileSync(model);
  const records = read('match');
  assert.equal(records.length, 2);
  assert.deepEqual(records[0].event.cluster, cluster);
  assert.deepEqual(records[0].event.parameters.map(p => p.value), ['5120', '9910', '131']);
  assert.equal(records[1].event, null);
  assert.equal(records[1].message, readFileSync(incoming, 'utf8').trimEnd().split('\n')[1]);
  assert.deepEqual(read('explain').map(t => t.selected?.cluster.id ?? null), [1, null]);
  assert.deepEqual(JSON.parse(run(['inspect', '--model', model])), [cluster]);
  assert.deepEqual(readFileSync(model), before);

  const resumed = JSON.parse(run(['train', '--resume', '--model', model, '--input', incoming]));
  const full = join(dir, 'full.json');
  const input = [orders, incoming].map(p => readFileSync(p, 'utf8').trimEnd()).join('\n');
  assert.deepEqual(resumed, JSON.parse(run(['train', '--model', full], input)));
  assert.deepEqual(JSON.parse(readFileSync(model)), JSON.parse(readFileSync(full)));
  console.log(tag, 'passed training, read-only match, explanation and resume checks');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
