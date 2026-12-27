#!/usr/bin/env node
'use strict';

const { createReadStream } = require('node:fs');
const { mkdtemp, readFile, rename, rm, writeFile, stat } = require('node:fs/promises');
const { once } = require('node:events');
const { dirname, join, resolve } = require('node:path');
const { createInterface } = require('node:readline');
const { parseArgs } = require('node:util');

const help = `Usage:
  moondrain train --model FILE [--input FILE] [--resume | engine options]
  moondrain analyze [--input FILE] [--top N] [engine options]
  moondrain match|explain --model FILE [--input FILE]
  moondrain inspect|export --model FILE [--top N]
  moondrain validate|stats --model FILE
  moondrain diff --model OLD --other NEW

Input defaults to stdin. Use --input - for a pipe.
Match and explain emit JSONL. For unknown lines match returns event=null
and message holds the original line. Explain reports the matching reason.
Train, analyze, inspect and export accept --format json|csv|table.
Stats, validate and diff each emit a JSON object.

Engine options for new models and analyze:
  --threshold N     similarity in (0, 1] (default 0.7)
  --depth N         prefix depth 0-16 (default 2)
  --max-children N  branch limit (default 32)
  --capacity N      active template limit (default 1024)
  --mask-profile N  0 legacy, 1 default, 2 network endpoints
  --config FILE     preprocessing JSON
Resume uses the settings stored in the model. Use --top N with N >= 1.
`;

const options = Object.fromEntries([
  ...['input', 'model', 'other', 'top', 'format', 'threshold', 'depth', 'max-children', 'capacity', 'config', 'mask-profile']
    .map(key => [key, { type: 'string' }]),
  ['resume', { type: 'boolean' }],
]);

const engineOptions = ['threshold', 'depth', 'max-children', 'capacity', 'config', 'mask-profile'];
const accepted = {
  train: ['input', 'model', 'resume', 'format', ...engineOptions],
  match: ['input', 'model'],
  analyze: ['input', 'top', 'format', ...engineOptions],
  inspect: ['model', 'top', 'format'],
  export: ['model', 'top', 'format'],
  validate: ['model'],
  explain: ['input', 'model'],
  diff: ['model', 'other'],
  stats: ['model'],
};

function integer(value, label, min, fallback) {
  if (value === undefined) return fallback;
  const parsed = Number(value);
  if (!/^\d+$/.test(value) || !Number.isInteger(parsed) || parsed < min || parsed > 2147483647) {
    throw new Error(`invalid --${label}: ${value}`);
  }
  return parsed;
}

async function emit(text) {
  if (!process.stdout.write(text + '\n')) await once(process.stdout, 'drain');
}

function checkModelSize(bytes) {
  if (bytes > 64 * 1024 * 1024) throw new Error('model exceeds 64 MiB');
}

async function saveModel(path, json) {
  checkModelSize(Buffer.byteLength(json, 'utf8') + 1);
  const destination = resolve(path);
  const temporary = await mkdtemp(join(dirname(destination), '.moondrain-'));
  try {
    const file = join(temporary, 'model.json');
    await writeFile(file, json + '\n', { encoding: 'utf8', mode: 0o600 });
    await rename(file, destination);
  } finally {
    await rm(temporary, { recursive: true, force: true });
  }
}

async function loadModel(bridge, path) {
  checkModelSize((await stat(path)).size);
  const bytes = await readFile(path);
  checkModelSize(bytes.length);
  const text = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(bytes);
  const engine = bridge.restore(text);
  if (engine == null) throw new Error(`invalid or unsupported model: ${path}`);
  return engine;
}

async function run(args) {
  const [command, ...flags] = args;
  if (command === undefined || command === '--help' || flags.includes('--help')) {
    process.stdout.write(help);
    return;
  }
  if (command === '--version') { process.stdout.write('moondrain 0.9.0\n'); return; }
  if (!Object.hasOwn(accepted, command)) throw new Error(`unknown command: ${command}`);
  const { values } = parseArgs({ args: flags, options });
  for (const key of Object.keys(values)) {
    if (!accepted[command].includes(key)) throw new Error(`--${key} is invalid for ${command}`);
  }
  if (command !== 'analyze' && !values.model) throw new Error('--model FILE is required');
  if (values.resume && engineOptions.some(key => values[key] !== undefined)) {
    throw new Error('--resume uses the engine settings in the saved model');
  }
  const top = integer(values.top, 'top', 1, Infinity);
  const format = values.format ?? 'json';
  if (!['json', 'csv', 'table'].includes(format)) throw new Error('invalid --format');
  let bridge;
  try {
    bridge = require('../_build/js/release/build/cmd/bridge/bridge.js');
  } catch (error) {
    if (error.code !== 'MODULE_NOT_FOUND') throw error;
    throw new Error('run moon build cmd/bridge --target js --release first');
  }

  let engine;
  if (['inspect', 'export', 'validate', 'explain', 'match', 'diff', 'stats'].includes(command) || values.resume) {
    engine = await loadModel(bridge, values.model);
  } else {
    const create = values.config ? bridge.configure_profile : bridge.create_profile;
    const threshold = Number(values.threshold ?? 0.7);
    if (!(threshold > 0 && threshold <= 1)) throw new Error('--threshold must be in (0, 1]');
    engine = create(
      threshold,
      integer(values.depth, 'depth', 0, 2),
      integer(values['max-children'], 'max-children', 1, 32),
      integer(values.capacity, 'capacity', 1, 1024),
      integer(values['mask-profile'], 'mask-profile', 0, 1),
      values.config ? await readFile(values.config, 'utf8') : undefined,
    );
    if (engine == null) throw new Error('invalid engine settings (threshold: (0, 1], depth: 0–16, mask-profile: 0–2)');
  }

  if (command === 'diff') {
    if (!values.other) throw new Error('--other FILE is required');
    const other = await loadModel(bridge, values.other);
    await emit(bridge.diff(engine, other));
    return;
  }
  if (command === 'stats') { await emit(bridge.stats(engine)); return; }
  if (!['inspect', 'export', 'validate'].includes(command)) {
    const input = values.input && values.input !== '-' ?
      createReadStream(values.input) : process.stdin;
    // Preserve bytes through readline so malformed UTF-8 can be attributed to a line.
    input.setEncoding('latin1');
    const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });
    const lines = createInterface({ input, crlfDelay: Infinity });
    try {
      let lineNumber = 0;
      for await (const raw of lines) {
        lineNumber += 1;
        let line;
        try {
          line = decoder.decode(Buffer.from(raw, 'latin1'));
        } catch {
          throw new Error(`line ${lineNumber}: invalid UTF-8`);
        }
        if (/^[ \t\r\n]*$/.test(line)) continue;
        if (command === 'explain') {
          await emit(bridge.explain(engine, line));
        } else if (command === 'match') {
          const event = bridge.match_line(engine, line);
          if (event === 'input_limit' || event === 'blank') {
            throw new Error(`line ${lineNumber}: ${event}`);
          }
          await emit(event ? `{"line":${lineNumber},"event":${event}}` :
            JSON.stringify({ line: lineNumber, event: null, message: line }));
        } else {
          if (!bridge.observe(engine, line)) {
            const { reason } = JSON.parse(bridge.explain(engine, line));
            const issue = ['input_limit', 'blank'].includes(reason) ? reason : 'engine counters exhausted';
            throw new Error(`line ${lineNumber}: ${issue}`);
          }
        }
      }
    } finally {
      lines.close();
      if (input !== process.stdin) input.destroy();
    }
  }

  if (command === 'train') await saveModel(values.model, bridge.snapshot(engine));
  if (command === 'validate') {
    await emit('{"valid":true}');
  } else if (command !== 'match' && command !== 'explain') {
    await emit(bridge.render(engine, format, top === Infinity ? 2147483647 : top));
  }
}

run(process.argv.slice(2)).catch(error => {
  process.stderr.write(`moondrain: ${error.message}\n`);
  process.exitCode = 1;
});
