'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { performance } = require('node:perf_hooks');
const { resolve } = require('node:path');
const bridge = require(process.env.MOONDRAIN_BRIDGE ?
  resolve(process.env.MOONDRAIN_BRIDGE) : '../_build/js/release/build/cmd/bridge/bridge.js');

const cases = ['single-json', 'single', 'mixed-100', 'mixed-10000', 'churn', 'match', 'restore'];
if (process.argv[2] !== '--worker') {
  const result = [];
  for (const name of cases) {
    for (let repetition = 0; repetition < 3; repetition += 1) {
      const worker = spawnSync(process.execPath, [__filename, '--worker', name], {
        encoding: 'utf8', timeout: 300000,
      });
      assert.equal(worker.status, 0, worker.stderr);
      const measured = JSON.parse(worker.stdout);
      result.push(measured);
      process.stderr.write(name + ' repetition ' + (repetition + 1) + ' passed\n');
    }
  }
  console.log(JSON.stringify({ node: process.version, platform: process.platform, arch: process.arch, result }, null, 2));
} else {
  const name = process.argv[3];
  assert.ok(cases.includes(name), 'unknown workload');
  const templates = ['mixed-10000', 'restore'].includes(name) ? 10000 :
    name === 'mixed-100' ? 100 : 1;
  const capacity = name === 'churn' ? 128 : Math.max(templates, 1024);
  const children = templates === 10000 ? 10001 : 32;
  const engine = bridge.create(1, 2, children, capacity);
  const lines = Array.from({ length: templates }, (_, index) => 'service' + index + ' request 100 finished');
  if (name !== 'churn') {
    for (const line of lines) bridge.learn(engine, line);
  }
  const before = name === 'match' ? bridge.snapshot(engine) : null;
  const encoded = name === 'restore' ? bridge.snapshot(engine) : null;
  const iterations = name === 'restore' ? 20 : 1000000;
  const start = performance.now();
  for (let index = 0; index < iterations; index += 1) {
    const line = lines[index % templates];
    if (name === 'restore') {
      const restored = bridge.restore(encoded);
      assert.ok(restored);
      assert.equal(JSON.parse(bridge.stats(restored)).active, templates);
    } else if (name === 'match') {
      assert.ok(bridge.contains(engine, line));
    } else if (name === 'single-json') {
      assert.ok(bridge.learn(engine, line));
    } else if (name === 'churn') {
      assert.ok(bridge.observe(engine, 'service' + index + ' request 100 finished'));
    } else {
      assert.ok(bridge.observe(engine, line));
    }
  }
  const seconds = (performance.now() - start) / 1000;
  const stats = JSON.parse(bridge.stats(engine));
  assert.equal(stats.active, name === 'churn' ? capacity : templates);
  assert.ok(stats.tree_nodes <= 1 + 2 * capacity);
  if (name === 'match') assert.equal(bridge.snapshot(engine), before);
  if (!['restore', 'match'].includes(name)) {
    assert.equal(BigInt(stats.processed), BigInt(iterations + (name === 'churn' ? 0 : templates)));
  }
  console.log(JSON.stringify({
    name, iterations, seconds, operationsPerSecond: Math.round(iterations / seconds),
    peakRssKiB: process.resourceUsage().maxRSS, capacity, children, active: stats.active,
    treeNodes: stats.tree_nodes, modelBytes: encoded ? Buffer.byteLength(encoded) : null,
  }));
}
