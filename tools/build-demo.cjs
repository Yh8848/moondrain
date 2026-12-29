'use strict';

const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const out = path.join(root, '_build/site');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const bridge = read('_build/js/release/build/cmd/bridge/bridge.js');
const version = read('moon.mod').match(/^version\s*=\s*"([^"]+)"/m)[1];
const examples = {
  orders: read('examples/orders.log').trim(),
  incoming: read('examples/next-release.log').trim(),
  checkout: read('examples/checkout.log').trim(),
  settings: read('examples/preprocessing.json'),
};
fs.mkdirSync(out, { recursive: true });
for (const file of ['index.html', 'style.css', 'app.js']) {
  fs.copyFileSync(path.join(root, 'web', file), path.join(out, file));
}
// Scope the CommonJS exports to the generated module, just as in Node.
fs.writeFileSync(path.join(out, 'engine.js'),
  'const exports = {};\n' + bridge + '\nexport default exports;\n' +
  'export const version = ' + JSON.stringify(version) + ';\n' +
  'export const samples = ' + JSON.stringify(examples) + ';\n');
