'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync, writeFileSync, truncateSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

test('README quickstart learns the orders and identifies the new release', () => {
  const root = join(__dirname, '..');
  const directory = mkdtempSync(join(tmpdir(), 'moondrain-readme-'));
  try {
    const readme = readFileSync(join(root, 'README.md'), 'utf8');
    const commands = readme.split(/\r?\n/).filter(line =>
      /^node cmd\/moondrain\.cjs (train|match) /.test(line));
    assert.equal(commands.length, 2);
    const [report, events] = commands.map(command => {
      const args = command.split(' ').slice(2);
      const index = args.indexOf('--model');
      assert.equal(args[index + 1], '_build/orders.json');
      args[index + 1] = join(directory, 'orders.json');
      const result = spawnSync(process.execPath, ['cmd/moondrain.cjs', ...args], {
        cwd: root, encoding: 'utf8', timeout: 10000,
      });
      assert.equal(result.status, 0, result.stderr);
      return result.stdout.trim().split(/\r?\n/).map(JSON.parse);
    });
    assert.deepEqual(report, [[{ id: 1, template: 'User <*> completed order <*> in <*> ms', count: 3 }]]);
    assert.equal(events.length, 2);
    assert.deepEqual(events[0].event.cluster, report[0][0]);
    assert.equal(events[1].event, null);
    assert.equal(events[1].message, 'Payment gateway timeout after 3000 ms');
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test('train, resume, inspect, and match through the CLI', () => {
  const directory = mkdtempSync(join(tmpdir(), 'moondrain-test-'));
  const model = join(directory, '模型 file.json');
  const input = join(directory, 'fixture.log');
  const run = (args, stdin = '') => spawnSync(
    process.execPath, [join(__dirname, 'moondrain.cjs'), ...args],
    { input: stdin, encoding: 'utf8', timeout: 10000 },
  );
  const success = (args, stdin) => {
    const result = run(args, stdin);
    assert.equal(result.status, 0, result.stderr);
    return result.stdout.trim().split('\n').map(JSON.parse);
  };
  try {
    writeFileSync(input, 'User 101 placed order 82\r\n\r\nUser 102 placed order 83');
    const [initial] = success(['train', '--input', input, '--model', model]);
    assert.deepEqual(initial, [{ id: 1, template: 'User <*> placed order <*>', count: 2 }]);
    const [known, unknown] = success(['match', '--model', model],
      'User 103 placed order 84\n\nPayment timed out');
    assert.equal(known.event.cluster.id, 1);
    assert.deepEqual(known.event.parameters.map(p => p.value), ['103', '84']);
    assert.deepEqual(unknown, { line: 3, event: null, message: 'Payment timed out' });
    assert.deepEqual(success(['inspect', '--model', model]), [initial]);
    success(['train', '--resume', '--model', model], 'User 104 placed order 85');
    assert.equal(success(['inspect', '--model', model])[0][0].count, 3);
    assert.equal(success(['stats', '--model', model])[0].processed, '3');
    assert.equal(success(['validate', '--model', model])[0].valid, true);
    assert.match(run(['export', '--model', model, '--format', 'csv']).stdout, /^id,count,template/);
    assert.match(run(['inspect', '--model', model, '--format', 'table']).stdout, /^ID\tCOUNT\tTEMPLATE/);
    assert.deepEqual(success(['diff', '--model', model, '--other', model])[0].added, []);
    assert.equal(success(['explain', '--model', model], 'User 100 placed order 101')[0].selected.cluster.id, 1);
    const trace = success(['explain', '--model', model], 'User 100 placed other 101')[0];
    assert.equal(trace.reason, 'token_conflict');
    assert.equal(trace.selected, null);
    assert.deepEqual(trace.conflicts, [{ id: 1, index: 3, expected: 'literal order', actual: 'literal other' }]);
    const before = readFileSync(model, 'utf8');
    const config = join(directory, 'config.json');
    writeFileSync(config, JSON.stringify({
      rules: [], protected_positions: [3], delimiters: '',
      max_line_length: 100, max_tokens: 10, max_token_length: 30, builtin_masks: true,
    }));
    assert.equal(success(['analyze', '--config', config, '--threshold', '0.5'],
      'HTTP GET /users 200\nHTTP GET /users 500')[0].length, 2);
    assert.equal(run(['analyze', '--config', config], 'x'.repeat(101)).status, 1);
    assert.equal(success(['analyze', '--mask-profile', '2'],
      'peer [::1]:443 ready\npeer [::ffff:192.0.2.1]:8080 ready')[0][0].count, 2);
    success(['train', '--model', join(directory, 'network.json'), '--mask-profile', '2'],
      'peer [fe80::1%eth0]:443 ready');
    const networkMatch = success(['match', '--model', join(directory, 'network.json')],
      'peer [::1]:8080 ready')[0];
    assert.equal(networkMatch.event.parameters[0].kind, 'ipv6_endpoint');
    assert.equal(networkMatch.event.parameters[0].value, '[::1]:8080');
    assert.equal(run(['train', '--model', model, '--resume', '--mask-profile', '2']).status, 1);
    const failed = run(['train', '--resume', '--input', input + '.missing', '--model', model]);
    assert.equal(failed.status, 1);
    assert.match(failed.stderr, /cannot read --input/);
    assert.equal(readFileSync(model, 'utf8'), before);
    writeFileSync(model, '{"version":');
    assert.match(run(['inspect', '--model', model]).stderr, /invalid or unsupported model/);
    truncateSync(model, 67108865);
    assert.match(run(['inspect', '--model', model]).stderr, /exceeds 64 MiB/);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

