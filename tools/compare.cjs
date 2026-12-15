'use strict';
const { spawnSync } = require('node:child_process');
const { resolve } = require('node:path');
const assert = require('node:assert/strict');

assert.ok(process.argv[2], 'provide the baseline bridge path');
const result = [];
for (let repetition = 0; repetition < 3; repetition += 1) {
  for (const version of ['baseline', 'current']) {
    const env = { ...process.env };
    if (version === 'baseline') env.MOONDRAIN_BRIDGE = resolve(process.argv[2]);
    else delete env.MOONDRAIN_BRIDGE;
    const worker = spawnSync(process.execPath, [resolve(__dirname, 'workloads.cjs'), '--worker', 'single-json'], {
      env, encoding: 'utf8', timeout: 300000,
    });
    assert.equal(worker.status, 0, worker.stderr);
    result.push({ version, repetition: repetition + 1, ...JSON.parse(worker.stdout) });
  }
}
console.log(JSON.stringify({ node: process.version, result }, null, 2));
