'use strict';
const assert = require('node:assert/strict');
const bridge = require('../_build/js/release/build/cmd/bridge/bridge.js');

assert.ok(global.gc, 'Run with node --expose-gc tools/retention.cjs');
const capacity = 128;
const depth = 2;
const engine = bridge.create(1, depth, capacity + 1, capacity);
const line = id => 'service' + id + ' region' + id + ' completed request 42';
const samples = [];
const interval = 250000;
for (let i = 1; i <= 1000000; i++) {
  assert.ok(bridge.observe(engine, line(i)));
  if (i % interval !== 0) continue;
  const stats = JSON.parse(bridge.stats(engine));
  assert.equal(Number(stats.processed), i);
  assert.equal(stats.created, i);
  assert.equal(stats.evicted, i - capacity);
  assert.equal(stats.active, capacity);
  assert.equal(stats.tree_nodes, 1 + depth * capacity);
  assert.equal(bridge.contains(engine, line(i - capacity)), false);
  assert.ok(bridge.contains(engine, line(i - capacity + 1)));
  assert.ok(bridge.contains(engine, line(i)));
  const snapshot = bridge.snapshot(engine);
  const restored = bridge.restore(snapshot);
  assert.ok(restored);
  assert.equal(bridge.snapshot(restored), snapshot);
  global.gc();
  const { heapUsed, rss } = process.memoryUsage();
  samples.push({ lines: i, heapUsed, rss, snapshotBytes: Buffer.byteLength(snapshot), ...stats });
}
console.log(JSON.stringify({
  node: process.version, platform: process.platform, arch: process.arch,
  capacity, depth, peakRssKiB: process.resourceUsage().maxRSS, samples,
}, null, 2));
