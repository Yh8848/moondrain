'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync, writeFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const dir = mkdtempSync(join(tmpdir(), 'drain-parity-'));
const commands = [[resolve(process.argv[2])], [process.execPath, join(__dirname, '../cmd/moondrain.cjs')]];

function compare(args, input = '', status = 0) {
  const results = commands.map(([exe, ...entry]) => {
    const result = spawnSync(exe, [...entry, ...args], {
      input, cwd: dir, encoding: 'utf8', timeout: 15000,
    });
    assert.ifError(result.error);
    assert.equal(result.status, status, JSON.stringify(args) + result.stderr);
    if (status) {
      assert.equal(result.stdout, '');
      assert.match(result.stderr, /^moondrain: .+/);
      return result.stderr.trim();
    }
    if (args.includes('--help')) return result.stdout.trim().replaceAll('\r\n', '\n');
    return result.stdout.trim().split(/\r?\n/).map(JSON.parse);
  });
  assert.deepEqual(results[0], results[1], JSON.stringify(args));
  return results[0];
}

try {
  const model = ['--model', 'saved.json'];
  const logs = '\uFEFF订单 17 成功\r订单 18 成功\r\n\n订单 19 成功\r';
  const [report] = compare(['train', ...model], logs);
  assert.deepEqual(report, [{ id: 1, template: '订单 <*> 成功', count: 3 }]);
  const before = readFileSync(join(dir, 'saved.json'));
  assert.equal(compare(['analyze', '--input', '.'], '', 1), 'moondrain: cannot read --input: .');
  assert.equal(compare(['train', '--model', 'missing/m.json'], 'x', 1),
    'moondrain: cannot save --model: missing/m.json');
  assert.equal(compare(['train', '--model', '.'], 'x', 1), 'moondrain: cannot save --model: .');
  const input = '\uFEFF订单 20 成功\r\n\r中文\uFEFF消息\n\uFEFF末尾\r尾行';
  writeFileSync(join(dir, 'input.log'), input);
  const outputs = compare(['match', ...model], input);
  assert.deepEqual(outputs.map(row => row.line), [1, 3, 4, 5]);
  assert.equal(outputs[0].event.cluster.id, 1);
  assert.deepEqual(outputs.slice(1).map(row => row.message), ['中文\uFEFF消息', '\uFEFF末尾', '尾行']);
  assert.deepEqual(compare(['match', ...model, '--input', 'input.log']), outputs);
  assert.deepEqual(compare(['match', ...model, '--input', '-'], input), outputs);
  const boundary = ' '.repeat(65535) + '\r\n订单 20 成功';
  writeFileSync(join(dir, 'input.log'), boundary);
  assert.equal(compare(['match', ...model, '--input', 'input.log'])[0].line, 2);
  for (const newline of ['\n', '\r', '\r\n']) {
    const sample = '\uFEFF订单 1 成功' + newline + '订单 2 成功';
    writeFileSync(join(dir, 'input.log'), sample);
    assert.deepEqual(compare(['analyze', '--input', 'input.log']), [report.map(row => ({ ...row, count: 2 }))]);
    assert.deepEqual(compare(['explain', ...model], sample).map(row => row.reason), ['matched', 'matched']);
  }
  assert.match(compare(['train', ...model, '--resume'], Buffer.from([65, 13, 66, 13, 10, 255]), 1), /line 3/);
  assert.match(compare(['train', '--help']), /wildcard/);
  compare(['analyze', '--threshold', '7e-1', '--depth', '2'], logs);
  writeFileSync(join(dir, 'broken.json'), '{');
  for (const args of [
    ['train', ...model, '--model', 'other.json'], ['train', ...model, '--resume', '--resume'],
    ['train', '--model='], ['train', '--model', ''], ['train', '--model', '--input', 'a'],
    ['analyze', '--input', '--help'], ['analyze', '--threshold=0.5'],
    ['analyze', '--threshold', '0x1'], ['analyze', '--threshold', '.7'],
    ['analyze', '--threshold', '+0.7'], ['analyze', '--depth', '2.0'],
    ['analyze', '--depth', '-1'], ['analyze', '--depth', '01'],
    ['analyze', '--capacity', '0'], ['analyze', '--config', 'broken.json'],
    ['validate', '--model', '.'], ['validate', '--model', 'broken.json'],
    ['train', ...model, '--input', 'missing.log'],
  ]) compare(args, 'sample', 1);
  assert.deepEqual(readFileSync(join(dir, 'saved.json')), before);
  console.log('Log line boundaries, BOM, option diagnostics and model preservation passed');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
