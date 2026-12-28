'use strict';
const assert = require('node:assert/strict');
const { execFileSync, spawn } = require('node:child_process');
const { once } = require('node:events');
const fs = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const native = [resolve(process.argv[2])];
const js = [process.execPath, join(__dirname, '../cmd/moondrain.cjs')];
const dir = fs.mkdtempSync(join(tmpdir(), 'drain-stop-'));
const model = join(dir, 'model.json');
const logs = join(dir, 'logs.txt');

async function interrupt([binary, ...entry]) {
  const train = [...entry, 'train', '--model', model];
  execFileSync(binary, train, { input: 'order 101 paid' });
  const original = fs.readFileSync(model);
  const watcher = fs.watch(dir);
  const child = spawn(binary, [...train, '--resume', '--input', logs], {
    stdio: ['ignore', 'ignore', 'pipe'], timeout: 60000,
  });
  const exit = once(child, 'close');
  let interrupted = false;
  watcher.on('change', (_, path) => {
    if (path?.includes('.moondrain-') && !interrupted) interrupted = child.kill('SIGKILL');
  });
  const [status, signal] = await exit.finally(() => watcher.close());
  assert.ok(interrupted && signal === 'SIGKILL', 'missed the staging window: ' + status);
  assert.ok(original.equals(fs.readFileSync(model)), 'published model changed before termination');
  for (const [exe, ...args] of [native, js]) {
    execFileSync(exe, [...args, 'validate', '--model', model]);
  }
  const [cluster] = JSON.parse(execFileSync(binary, [...train, '--resume'], { input: 'order 102 paid' }));
  assert.equal(cluster.count, 2);
  console.log(binary, 'interrupted before replacement, old model validated and resumed');
}

async function main() {
  try {
    const body = 'x'.repeat(60000);
    fs.writeFileSync(logs, Array.from({ length: 480 }, (_, i) => 'svc' + i + body + ' ready').join('\n'));
    await interrupt(native);
    await interrupt(js);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
