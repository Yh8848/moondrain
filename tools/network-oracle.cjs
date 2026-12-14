'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const bridge = require('../_build/js/release/build/cmd/bridge/bridge.js');
const cases = JSON.parse(readFileSync(0, 'utf8'));
for (const { text, kind } of cases) {
  const engine = bridge.create_profile(0.7, 2, 32, 1024, 2);
  const event = JSON.parse(bridge.learn(engine, 'peer ' + text + ' ready'));
  const actual = event.parameters[0]?.kind ?? null;
  assert.equal(actual, kind, text);
  if (kind) assert.equal(event.parameters[0].value, text);
}
console.log(cases.length + ' independent network oracle cases passed');
