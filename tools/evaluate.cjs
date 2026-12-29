'use strict';

const bridge = require('../_build/js/release/build/cmd/bridge/bridge.js');
const { readFileSync } = require('node:fs');
const { performance } = require('node:perf_hooks');

const mode = process.argv[2];
const churn = mode === '--churn';
const engine = bridge.create(churn ? 1 : 0.7, 2, 32, churn ? 128 : 1024);
if (mode === '--loghub') {
  const batches = JSON.parse(readFileSync(0, 'utf8'));
  let count = 0;
  const start = performance.now();
  for (const { dataset, lines, clusters } of batches) {
    const miner = bridge.create(0.7, 2, 32, 1024);
    for (const line of lines) {
      if (!bridge.learn(miner, line)) throw Error(`${dataset}: rejected line`);
      count++;
    }
    if (JSON.parse(bridge.summary(miner)).length !== clusters) {
      throw Error(`${dataset}: unexpected template count`);
    }
  }
  const seconds = (performance.now() - start) / 1000;
  console.log(JSON.stringify({
    node: process.version, platform: process.platform, arch: process.arch,
    lines: count, seconds, linesPerSecond: Math.round(count / seconds),
    peakRssKiB: process.resourceUsage().maxRSS,
  }));
} else if (mode === '--benchmark' || mode === '--long' || churn) {
  const start = performance.now();
  const count = churn ? 100_000 : (mode === '--long' ? 10_000_000 : 1_000_000);
  for (let i = 0; i < count; i += 1) {
    const line = churn
      ? `service${i} received request ${i + 100}`
      : `User ${i} completed order ${i + 100} in ${i % 1000} ms`;
    bridge.learn(engine, line);
  }
  const seconds = (performance.now() - start) / 1000;
  console.log(JSON.stringify({
    lines: count, seconds, linesPerSecond: Math.round(count / seconds),
    peakRssKiB: process.resourceUsage().maxRSS,
    active: JSON.parse(bridge.summary(engine)).length,
  }));
  if (churn && JSON.parse(bridge.summary(engine)).length !== 128) {
    throw new Error('live cluster count differs from configured capacity');
  }
} else {
  const lines = JSON.parse(readFileSync(0, 'utf8'));
  const batch = Array.isArray(lines[0]) ? lines : [lines];
  const trace = mode === '--trace';
  const results = batch.map(lines => {
    const miner = bridge.create(
      Number(process.env.MOONDRAIN_THRESHOLD ?? 0.7),
      Number(process.env.MOONDRAIN_DEPTH ?? 2),
      32, 1024,
    );
    return lines.map(line => {
      const encoded = bridge.learn(miner, line);
      if (!encoded) return null;
      const { cluster } = JSON.parse(encoded);
      return trace ? {
        id: cluster.id, template: cluster.template, count: cluster.count,
      } : cluster.id;
    });
  });
  console.log(JSON.stringify(Array.isArray(lines[0]) ? results : results[0]));
}
