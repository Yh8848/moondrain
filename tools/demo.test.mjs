import { test } from 'node:test';
import assert from 'node:assert/strict';
import engine, { samples } from '../_build/site/engine.js';

test('browser module learns orders and flags the new timeout without updating counts', () => {
  const model = engine.create(0.7, 2, 32, 1024);
  for (const line of samples.orders.split(/\r?\n/)) engine.learn(model, line);
  const before = engine.snapshot(model);
  const [known, unknown] = samples.incoming.split(/\r?\n/);
  assert.deepEqual(JSON.parse(engine.match_line(model, known)).parameters.map(p => p.value),
    ['5120', '9910', '131']);
  assert.equal(engine.match_line(model, unknown), '');
  assert.equal(engine.snapshot(model), before);
});

test('checkout preprocessing keeps HTTP status codes separate', () => {
  const model = engine.configure(0.7, 2, 32, 1024, samples.settings);
  for (const line of samples.checkout.split(/\r?\n/)) engine.learn(model, line);
  const summary = JSON.parse(engine.summary(model));
  assert.deepEqual(summary.map(t => t.count), [3, 2, 1]);
  assert.match(summary[0].template, / 503 /);
});
