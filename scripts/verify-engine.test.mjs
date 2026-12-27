import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { appendFileSync, cpSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';

const verifier = new URL('../packages/browser-tls/scripts/verify-engine.mjs', import.meta.url).pathname;
const engine = new URL('../packages/browser-tls/engine/', import.meta.url).pathname;
const run = args => execFileSync(process.execPath, [verifier, ...args], { encoding: 'utf8', stdio: 'pipe' });

test('engine manifest matches the reviewed sources and outputs, and a tampered engine fails', () => {
  assert.match(run([]), /hashes verified/);
  const copy = mkdtempSync(join(tmpdir(), 'byos-engine-'));
  try {
    cpSync(engine, copy, { recursive: true });
    appendFileSync(join(copy, 'motive_browser_tls.d.ts'), '\n// tampered\n');
    assert.throws(() => run(['--engine-dir', copy]), /hash mismatch: motive_browser_tls\.d\.ts/);
  } finally {
    rmSync(copy, { recursive: true, force: true });
  }
});
