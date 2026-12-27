// Checks every kit source against the package forbids exported from .ael/system.k
// (`./formal/specify boundaries --linter eslint --write .ael/boundaries.eslint.json`).
// AEL itself does not see bare type-only `@byos/*` imports, so this scan covers them too.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const { zones } = JSON.parse(readFileSync(join(root, '.ael/boundaries.eslint.json'), 'utf8'));
const packageOf = (glob) => /^packages\/([^/]+)\//.exec(glob)?.[1];

/** target package -> packages it must not import */
function forbiddenTable() {
  const table = new Map();
  for (const zone of zones) {
    for (const target of zone.target) {
      const from = packageOf(target);
      if (!from) continue;
      const set = table.get(from) ?? new Set();
      for (const source of zone.from) if (packageOf(source)) set.add(packageOf(source));
      table.set(from, set);
    }
  }
  return table;
}

const specifiers = (code) => [...code.matchAll(/(?:\bfrom\s*|\bimport\s*\(?\s*|\brequire\s*\(\s*)['"]([^'"]+)['"]/g)].map((m) => m[1]);

/** Kit package a specifier in `file` points at, if any. */
function target(specifier, file) {
  const bare = /^@byos\/([a-z-]+)/.exec(specifier);
  if (bare) return bare[1];
  if (!specifier.startsWith('.')) return undefined;
  return /^packages\/([^/]+)\//.exec(relative(root, resolve(file, '..', specifier)))?.[1];
}

function violations(pkg, file, code, forbidden) {
  return specifiers(code).flatMap((specifier) => {
    const to = target(specifier, file);
    return to && to !== pkg && forbidden.has(to) ? [`${relative(root, file)} imports ${specifier}`] : [];
  });
}

function sources(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return ['node_modules', 'dist', '.build', 'target'].includes(entry.name) ? [] : sources(path);
    return /\.(?:[cm]?[jt]sx?)$/.test(entry.name) ? [path] : [];
  });
}

test('boundary check: package imports follow the AEL forbids, including type-only imports', () => {
  const table = forbiddenTable();
  assert.ok(table.get('core')?.size >= 11, 'core must be forbidden from every other kit package');
  assert.ok(table.get('commands')?.has('core'), 'commands must be forbidden from core');
  const found = [];
  for (const [pkg, forbidden] of table) {
    for (const file of sources(join(root, 'packages', pkg))) found.push(...violations(pkg, file, readFileSync(file, 'utf8'), forbidden));
  }
  assert.deepEqual(found, []);
  // Negative control: the same scan catches a bare type-only import and a relative one.
  const core = join(root, 'packages/core/src/x.ts');
  assert.equal(violations('core', core, "import type { X } from '@byos/providers';", table.get('core')).length, 1);
  assert.equal(violations('core', core, "import { y } from '../../react/src/index.js';", table.get('core')).length, 1);
});
