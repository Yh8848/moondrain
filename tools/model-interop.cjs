'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } = require('node:fs');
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

function checkRejections(command, model) {
  const config = join(directory, 'limits.json');
  writeFileSync(config, JSON.stringify({
    rules: [], protected_positions: [], delimiters: '=',
    max_line_length: 20, max_tokens: 3, max_token_length: 8, builtin_masks: true,
  }));
  run(command, ['train', '--model', model, '--config', config], 'a b c');
  const original = readFileSync(model);
  function reject(args, input, expected) {
    const [binary, ...entry] = command;
    const result = spawnSync(binary, [...entry, ...args, '--model', model], {
      input, encoding: 'utf8', timeout: 60000, stdio: ['pipe', 'ignore', 'pipe'],
    });
    assert.ifError(result.error);
    assert.equal(result.status, 1, result.stderr);
    assert.match(result.stderr, expected);
    assert.deepEqual(readFileSync(model), original);
  }
  for (const args of [['match'], ['train', '--resume']]) {
    for (const line of ['123456789', 'a=b=c=d', '12345678 12345678 123']) {
      reject(args, 'a b c\n\n' + line, /line 3: input_limit/);
    }
    reject(args, 'a b c\n===', /line 2: blank/);
    reject(args, Buffer.from([97, 10, 0xff]), /line 2: invalid UTF-8/);
  }
  const [miss] = run(command, ['match', '--model', model], '12345678 12345678 12');
  assert.equal(miss.event, null);
  const [trace] = run(command, ['explain', '--model', model], '123456789');
  assert.equal(trace.reason, 'input_limit');
  assert.deepEqual(run(command, ['validate', '--model', model]), [{ valid: true }]);
}

function checkOversizedResume(command, model) {
  run(command, ['train', '--model', model, '--threshold', '1'], 'old model');
  const original = readFileSync(model);
  const files = readdirSync(directory);
  // UTF-8 exceeds 64 MiB while the serialized UTF-16 code unit count fits.
  const body = Array(15).fill('字'.repeat(25000)).join(' ');
  const input = join(directory, 'large.log');
  writeFileSync(input, Array.from({ length: 61 }, (_, i) => `service${i} ${body}`).join('\n'));
  try {
    const [binary, ...entry] = command;
    const result = spawnSync(binary, [...entry, 'train', '--resume', '--model', model, '--input', input], {
      encoding: 'utf8', timeout: 60000, stdio: ['ignore', 'ignore', 'pipe'],
    });
    assert.ifError(result.error);
    assert.equal(result.status, 1, result.stderr);
    assert.match(result.stderr, /exceeds 64 MiB/);
  } finally {
    rmSync(input, { force: true });
  }
  assert.deepEqual(readdirSync(directory), files);
  assert.deepEqual(readFileSync(model), original);
  run(command, ['train', '--model', model, '--resume'], 'old model');
  assert.equal(run(command, ['inspect', '--model', model])[0][0].count, 2);
}

try {
  const train = (command, model) => run(command,
    ['train', '--model', model, '--mask-profile', '2', '--capacity', '2'], fixture);
  assert.deepEqual(train(native, nativeModel), train(js, jsModel));
  const snapshot = path => JSON.parse(readFileSync(path, 'utf8'));
  const longPrefix = '订单'.repeat(512);
  for (const [writer, reader] of [[native, js], [js, native]]) {
    const path = join(directory, 'compact.json');
    const record = longPrefix + ' 123 accepted';
    run(writer, ['train', '--model', path], record);
    const saved = snapshot(path);
    assert.equal(saved.version, 4);
    assert.equal(saved.clusters[0].path[0], ':');
    assert.equal(run(reader, ['match', '--model', path], record)[0].event.cluster.id, 1);
    run(reader, ['train', '--model', path, '--resume'], longPrefix + ' 456 accepted');
    assert.equal(run(writer, ['inspect', '--model', path])[0][0].count, 2);
  }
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
  for (const [command, model] of [[native, nativeModel], [js, jsModel]]) {
    checkRejections(command, model);
    checkOversizedResume(command, model);
  }
  console.log('Rejected inputs and oversized snapshots preserve the previous model');
} finally {
  rmSync(directory, { recursive: true, force: true });
}
