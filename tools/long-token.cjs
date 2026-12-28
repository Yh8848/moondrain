'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const { tmpdir, cpus } = require('node:os');
const { resolve, join } = require('node:path');
const binary = resolve(process.argv[2]);
const dir = fs.mkdtempSync(join(tmpdir(), 'drain-prefix-'));
const settings = require('../examples/preprocessing.json');
const mib = 1024 * 1024;
const samples = [];

function train(depth) {
  const start = performance.now();
  const result = spawnSync(binary, ['train', '--model', 'm.json', '--config', 'config.json',
    '--input', 'input.log', '--depth', String(depth)], {
    cwd: dir, stdio: ['ignore', 'ignore', 'pipe'], encoding: 'utf8', timeout: 120000,
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  return Math.round(performance.now() - start);
}

try {
  fs.writeFileSync(join(dir, 'config.json'), JSON.stringify({
    ...settings, max_line_length: 9 * mib, max_token_length: 8 * mib,
  }));
  fs.writeFileSync(join(dir, 'input.log'), 'warm up');
  train(1);
  for (const size of [1, 2, 4, 8]) {
    fs.writeFileSync(join(dir, 'input.log'), 'x'.repeat(size * mib) + ' ready\n');
    const runs = [[], []];
    const sizes = [];
    for (let round = 0; round < 3; round++) {
      for (const depth of round % 2 ? [1, 0] : [0, 1]) {
        runs[depth].push(train(depth));
        sizes[depth] = fs.statSync(join(dir, 'm.json')).size;
      }
    }
    assert.equal(sizes[1] - sizes[0], size * mib + 3);
    samples.push({ size, runs, sizes });
  }
  console.log(JSON.stringify({ cpu: cpus()[0].model, platform: process.platform, samples }));
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
