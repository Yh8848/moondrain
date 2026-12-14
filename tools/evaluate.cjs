'use strict';

const bridge = require('../_build/js/release/build/cmd/bridge/bridge.js');
const { readFileSync } = require('node:fs');
const { performance } = require('node:perf_hooks');

const engine = bridge.create(0.7, 2, 32, 1024);
if (process.argv[2] === '--benchmark') {
  const start = performance.now();
  const count = 1_000_000;
  for (let i = 0; i < count; i += 1) {
    bridge.learn(engine, `User ${i} completed order ${i + 100} in ${i % 1000} ms`);
  }
  const seconds = (performance.now() - start) / 1000;
  console.log(JSON.stringify({
    lines: count, seconds, linesPerSecond: Math.round(count / seconds),
    peakRssKiB: process.resourceUsage().maxRSS,
    active: JSON.parse(bridge.summary(engine)).length,
  }));
} else {
  const lines = JSON.parse(readFileSync(0, 'utf8'));
  const assignments = lines.map(line => {
    const event = bridge.learn(engine, line);
    return event ? JSON.parse(event).cluster.id : null;
  });
  console.log(JSON.stringify(assignments));
}
