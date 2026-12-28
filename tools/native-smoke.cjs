'use strict';
const { spawnSync } = require('node:child_process');
const { mkdtempSync, rmSync, writeFileSync, readFileSync, truncateSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');
const assert = require('node:assert/strict');

const binary = resolve(process.argv[2]);
const directory = mkdtempSync(join(tmpdir(), 'moondrain-native-'));
const model = join(directory, 'model.json');
function run(args, input = '', expected = 0) {
  const result = spawnSync(binary, args, { input, encoding: 'utf8', timeout: 10000 });
  assert.equal(result.status, expected, result.stderr);
  return result.stdout.trim();
}
try {
  const logs = 'User 10 completed order 90\nUser 20 completed order 91\n';
  const report = JSON.parse(run(['train', '--model', model], logs));
  assert.equal(report[0].count, 2);
  const before = readFileSync(model, 'utf8');
  const match = run(['match', '--model', model], 'User 30 completed order 92\nPayment timed out');
  const records = match.split('\n').map(JSON.parse);
  assert.equal(records[0].event.cluster.id, 1);
  assert.equal(records[1].event, null);
  assert.equal(readFileSync(model, 'utf8'), before);
  run(['train', '--model', model, '--resume'], 'User 40 completed order 93');
  assert.equal(JSON.parse(run(['inspect', '--model', model]))[0].count, 3);
  assert.equal(JSON.parse(run(['explain', '--model', model], 'User 50 completed order 94')).selected.cluster.id, 1);
  const trace = JSON.parse(run(['explain', '--model', model], 'User 50 completed task 94'));
  assert.equal(trace.reason, 'token_conflict');
  assert.equal(trace.selected, null);
  assert.deepEqual(trace.conflicts, [{ id: 1, index: 3, expected: 'literal order', actual: 'literal task' }]);
  const input = join(directory, 'log.txt');
  writeFileSync(input, logs);
  assert.equal(JSON.parse(run(['analyze', '--input', input]))[0].count, 2);
  assert.equal(JSON.parse(run(['validate', '--model', model])).valid, true);
  assert.match(run(['export', '--model', model, '--format', 'csv']), /^id,count,template/);
  assert.match(run(['inspect', '--model', model, '--format', 'table']), /^ID\tCOUNT\tTEMPLATE/);
  assert.equal(JSON.parse(run(['stats', '--model', model])).processed, '3');
  assert.equal(JSON.parse(run(['diff', '--model', model, '--other', model])).added.length, 0);
  assert.equal(run(['--version']), 'moondrain 0.10.0');
  run(['train', '--model', model, '--capacity', '0'], '', 1);
  const config = join(directory, 'config.json');
  writeFileSync(config, JSON.stringify({
    rules: [], protected_positions: [3], delimiters: '',
    max_line_length: 100, max_tokens: 10, max_token_length: 30, builtin_masks: true,
  }));
  const protectedReport = JSON.parse(run(['analyze', '--config', config, '--threshold', '0.5'],
    'HTTP GET /users 200\nHTTP GET /users 500'));
  assert.equal(protectedReport.length, 2);
  const networkReport = JSON.parse(run(['analyze', '--mask-profile', '2'],
    'peer [::1]:443 ready\npeer [::ffff:192.0.2.1]:8080 ready'));
  assert.equal(networkReport.length, 1);
  assert.equal(networkReport[0].count, 2);
  run(['analyze', '--mask-profile', '3'], '', 1);
  run(['analyze', '--config', config], 'x'.repeat(101), 1);
  truncateSync(model, 67108865);
  run(['inspect', '--model', model], '', 1);
  console.log('Native CLI training, stdin, files, restore, explain, and validation passed');
} finally {
  rmSync(directory, { recursive: true, force: true });
}
