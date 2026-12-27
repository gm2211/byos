import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { ESLint } from 'eslint';

const root = fileURLToPath(new URL('../', import.meta.url));
const eslint = new ESLint({ cwd: root, overrideConfigFile: 'eslint.config.mjs' });
const fixture = (name) => readFile(new URL(`fixtures/${name}`, import.meta.url), 'utf8');

async function lint(code, filePath) {
  const [result] = await eslint.lintText(code, { filePath });
  return result.messages;
}

// Every `// violation` line of the bad fixture must be reported with the requirement's name,
// in each package the rule covers; the good fixture must be completely clean there.
async function check(name, requirement, packages) {
  const bad = await fixture(`${name}.bad.ts`);
  const good = await fixture(`${name}.good.ts`);
  const expected = bad.split('\n').flatMap((line, index) => (line.includes('// violation') ? [index + 1] : []));
  assert.ok(expected.length > 0);
  for (const pkg of packages) {
    const filePath = `packages/${pkg}/src/x.ts`;
    const reported = (await lint(bad, filePath))
      .filter((message) => message.message.includes(`Requirement "${requirement}"`))
      .map((message) => message.line);
    assert.deepEqual([...new Set(reported)].sort((a, b) => a - b), expected, filePath);
    assert.deepEqual(await lint(good, filePath), [], filePath);
  }
}

test('project rule: browser packages never import Node built-ins', async () => {
  await check('browser-node-import', 'Browser packages never import Node built-ins', [
    'core', 'commands', 'providers', 'browser-tls', 'codex', 'react',
  ]);
});

test('project rule: local runtimes keep tokens out of browser storage', async () => {
  await check('local-runtime-storage', 'Local runtimes keep tokens out of browser storage', [
    'chatgpt-local', 'claude-local', 'grok-local', 'gemini-local', 'mlx-local',
  ]);
});

test('project rule: command palette stays provider-free', async () => {
  await check('palette-provider', 'Command palette stays provider-free', ['commands']);
});
