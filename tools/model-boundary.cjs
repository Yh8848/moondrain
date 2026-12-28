'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const tmp = fs.mkdtempSync(join(tmpdir(), 'drain-size-'));
const native = [resolve(process.argv[2])];
const js = [process.execPath, join(__dirname, '../cmd/moondrain.cjs')];
const model = join(tmp, 'model.json');
const input = join(tmp, 'input.log');
const limit = 64 * 1024 * 1024;

function run([binary, ...entry], args, expected = 0) {
  const result = spawnSync(binary, [...entry, ...args, '--model', model], {
    stdio: ['ignore', 'ignore', 'pipe'], timeout: 120000, encoding: 'utf8',
  });
  assert.ifError(result.error);
  assert.equal(result.status, expected, result.stderr);
  if (expected) assert.match(result.stderr, /exceeds 64 MiB/);
}

// Keep all IDs, counters and routes fixed. Each extra ASCII byte adds one
// byte to a literal with depth zero. Calibrate each serializer independently.
function fixture(extra) {
  const fd = fs.openSync(input, 'w');
  try {
    for (let i = 0; i < 1024; i++) {
      const length = Math.floor(extra / 1024) + Number(i < extra % 1024);
      const prefix = 'svc' + String(i).padStart(4, '0');
      assert.ok(prefix.length + length <= 65536);
      fs.writeFileSync(fd, prefix + 'x'.repeat(length) + '\n');
    }
  } finally {
    fs.closeSync(fd);
  }
}

try {
  for (const command of [native, js]) {
    const train = ['train', '--depth', '0', '--threshold', '1', '--input', input];
    fixture(0);
    run(command, train);
    const extra = limit - fs.statSync(model).size;
    fixture(extra);
    run(command, train);
    assert.equal(fs.statSync(model).size, limit);
    for (const reader of [native, js]) run(reader, ['validate']);
    const original = fs.readFileSync(model);
    fixture(extra + 1);
    run(command, train, 1);
    assert.ok(original.equals(fs.readFileSync(model)));
    fs.appendFileSync(model, ' ');
    for (const reader of [native, js]) run(reader, ['validate'], 1);
    assert.deepEqual(fs.readdirSync(tmp).sort(), ['input.log', 'model.json']);
    console.log(command[0], '64 MiB accepted, one extra byte rejected on write and read');
  }
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}
