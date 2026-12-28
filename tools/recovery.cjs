'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { closeSync, mkdtempSync, openSync, readFileSync, readdirSync, writeFileSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const native = [resolve(process.argv[2])];
const js = [process.execPath, join(__dirname, '../cmd/moondrain.cjs')];
const dir = mkdtempSync(join(tmpdir(), 'drain-recovery-'));
const left = join(dir, 'left.json');
const right = join(dir, 'right.json');
const read = path => JSON.parse(readFileSync(path, 'utf8'));

function run([binary, ...entry], args, input = '', expected = 0) {
  // Invalid snapshots can terminate the CLI before spawnSync writes to stdin.
  // Keep checking the actual exit code and diagnostics without racing the pipe.
  const options = { cwd: dir, encoding: 'utf8', timeout: 30000, maxBuffer: 8 * 1024 * 1024 };
  let result;
  if (expected && input) {
    const file = join(dir, 'rejected-input.log');
    writeFileSync(file, input);
    const fd = openSync(file, 'r');
    try {
      result = spawnSync(binary, [...entry, ...args], { ...options, stdio: [fd, 'pipe', 'pipe'] });
    } finally {
      closeSync(fd);
      rmSync(file);
    }
  } else {
    result = spawnSync(binary, [...entry, ...args], { ...options, input });
  }
  assert.ifError(result.error);
  assert.equal(result.status, expected, args.join(' ') + ' ' + result.stderr);
  if (expected) {
    assert.ok(result.stderr.trim());
    assert.equal(result.stdout, '');
    return;
  }
  return result.stdout.trim().split(/\r?\n/).map(JSON.parse);
}

function checkMasks(command) {
  const model = join(dir, 'endpoint.json');
  const config = join(dir, 'rules.json');
  const args = ['--model', model];
  const log = 'peer [::1]:80 ready';
  run(command, ['train', ...args, '--mask-profile', '2'], log);
  const saved = readFileSync(model);
  const data = JSON.parse(saved);
  for (const change of [{ mask_profile: 1 }, { version: 2 },
    { settings: { ...data.settings, builtin_masks: false } }]) {
    const changed = JSON.stringify({ ...data, ...change });
    writeFileSync(model, changed);
    run(command, ['validate', ...args], '', 1);
    run(command, ['train', ...args, '--resume'], log, 1);
    assert.equal(readFileSync(model, 'utf8'), changed);
  }
  writeFileSync(model, saved);
  writeFileSync(config, JSON.stringify({
    ...data.settings, rules: [{ name: 'hex', prefix: 'ID-', suffix: '' }],
  }));
  run(command, ['train', ...args, '--config', config, '--depth', '0'], 'a ID-12 b\na 0x1f b', 1);
  assert.deepEqual(readFileSync(model), saved);
  const [report] = run(command, ['train', ...args, '--resume'], 'peer [::2]:81 ready');
  assert.equal(report[0].count, 2);
}

function checkRecovery(command) {
  run(command, ['train', '--model', left], 'User paid invoice');
  const backup = readFileSync(left);
  const model = JSON.parse(backup);
  const invalidBytes = Buffer.from(backup);
  const index = invalidBytes.indexOf('invoice');
  assert.ok(index >= 0);
  invalidBytes[index] = 0xff;
  const damaged = [
    backup.subarray(0, Math.floor(backup.length / 2)),
    invalidBytes,
    '{"version":3,' + backup.toString().slice(1),
    JSON.stringify({ ...model, version: 999 }),
    JSON.stringify({ ...model, clusters: [] }),
    JSON.stringify({ ...model, clock: '2' }),
  ];
  for (const data of damaged) {
    writeFileSync(left, data);
    run(command, ['validate', '--model', left], '', 1);
    run(command, ['train', '--model', left, '--resume'], 'User paid invoice', 1);
    assert.deepEqual(readFileSync(left), Buffer.from(data));
  }
  writeFileSync(left, backup);
  const [summary] = run(command, ['train', '--model', left, '--resume'], 'User paid invoice');
  assert.equal(summary[0].count, 2);
}

function checkReplay() {
  let state = 0x19ab2026;
  function draw(bound) {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return (state >>> 8) % bound;
  }
  const names = ['支付', 'cache', '磁盘', 'peer', '请求🚀', 'db', 'svc', 'queue'];
  const lines = Array.from({ length: 2048 }, () => {
    const id = draw(50000);
    const peer = ['[::1]:443', '192.0.2.1', 'node' + draw(32), 'host-' + id][draw(4)];
    return [names[draw(names.length)], peer, draw(2) ? 'ok' : 'failed', id,
      'in', draw(1000), 'ms'].join(draw(2) ? ' ' : '\t');
  });
  const settings = ['--mask-profile', '2', '--capacity', '47', '--max-children', '4', '--threshold', '1'];
  const first = lines.slice(0, 1024).join('\r\n');
  const rest = lines.slice(1024).join('\n');
  run(native, ['train', '--model', left, ...settings], first);
  run(js, ['train', '--model', right, ...settings], first);
  assert.deepEqual(read(left), read(right));
  run(js, ['train', '--resume', '--model', left], rest);
  run(native, ['train', '--resume', '--model', right], rest);
  const full = join(dir, 'full.json');
  run(native, ['train', '--model', full, ...settings], lines.join('\n'));
  const expected = read(full);
  assert.equal(expected.clusters.length, 47);
  assert.ok(expected.next_id > 48);
  assert.deepEqual(read(left), expected);
  assert.deepEqual(read(right), expected);
  const probe = lines.slice(-256).reverse().join('\n');
  for (const command of ['match', 'explain']) {
    const actual = run(native, [command, '--model', left], probe);
    assert.equal(actual.length, 256);
    assert.deepEqual(actual, run(js, [command, '--model', right], probe));
  }
  assert.deepEqual(read(left), expected);
  assert.deepEqual(read(right), expected);
}

try {
  // An existing directory cannot be replaced by a regular file. This
  // exercises clean-up after the staged write succeeds and rename fails.
  const destination = mkdtempSync(join(dir, 'directory-'));
  const entries = readdirSync(dir).sort();
  for (const command of [native, js]) {
    run(command, ['train', '--model', destination], 'order 101 paid', 1);
    assert.deepEqual(readdirSync(dir).sort(), entries);
  }
  checkMasks(native);
  checkMasks(js);
  checkRecovery(native);
  checkRecovery(js);
  checkReplay();
  console.log('Corrupt model rejection, backup recovery and seeded replay passed');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
