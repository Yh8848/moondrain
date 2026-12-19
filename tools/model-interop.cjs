'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const directory = mkdtempSync(join(tmpdir(), 'moondrain-interop-'));
const native = [resolve(process.argv[2])];
const js = [process.execPath, join(__dirname, '../cmd/moondrain.cjs')];
const nativeModel = join(directory, '原生模型.json');
const jsModel = join(directory, 'JS 模型.json');
const fixture = [
  'peer [fe80::1%eth0]:443 ready',
  'peer [::ffff:192.0.2.1]:8080 ready',
  'disk healthy',
  '磁盘 ready',
].join('\n');
const suffix = 'peer [::1]:123 ready\nnew job';
const incoming = 'peer [::2]:8080 ready\ndisk missing\n磁盘 ready';

function run(command, args, stdin = '') {
  const [binary, ...entry] = command;
  const { error, status, stdout, stderr } = spawnSync(binary, [...entry, ...args], {
    input: stdin, encoding: 'utf8', timeout: 15000,
  });
  assert.ifError(error);
  assert.equal(status, 0, stderr);
  return stdout.trim().split('\n').map(JSON.parse);
}

try {
  const train = (command, model) => run(command,
    ['train', '--model', model, '--mask-profile', '2', '--capacity', '2'], fixture);
  assert.deepEqual(train(native, nativeModel), train(js, jsModel));
  const snapshot = path => JSON.parse(readFileSync(path, 'utf8'));
  assert.deepEqual(snapshot(nativeModel), snapshot(jsModel));
  const resume = (command, model) => run(command, ['train', '--model', model, '--resume'], suffix);
  assert.deepEqual(resume(js, nativeModel), resume(native, jsModel));
  const expected = snapshot(nativeModel);
  assert.deepEqual(snapshot(jsModel), expected);
  const explain = (command, model) => run(command, ['explain', '--model', model], incoming);
  const traces = explain(native, nativeModel);
  assert.deepEqual(traces, explain(js, jsModel));
  assert.deepEqual(traces.map(trace => trace.reason), ['matched', 'no_prefix_candidate', 'no_prefix_candidate']);
  const unknown = '  磁盘 "故障"\t ';
  const matchInput = ['peer [::2]:8080 ready', '', unknown, 'disk missing'].join('\r\n');
  const match = (command, model) => run(command, ['match', '--model', model], matchInput);
  const records = match(native, nativeModel);
  assert.deepEqual(records, match(js, jsModel));
  assert.ok(records[0].event);
  assert.deepEqual(records.slice(1), [
    { line: 3, event: null, message: unknown },
    { line: 4, event: null, message: 'disk missing' },
  ]);
  assert.deepEqual(snapshot(nativeModel), expected);
  assert.deepEqual(snapshot(jsModel), expected);
  console.log('Native and JS models interchange and resume identically');
} finally {
  rmSync(directory, { recursive: true, force: true });
}
