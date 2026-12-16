import { test } from 'node:test';
import assert from 'node:assert/strict';
import { chmod, mkdtemp, readdir, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createGeminiClient, standInSignIn, validSignIn, imageMime, GeminiError, type CredentialStore } from '../dist/index.js';

// Synthetic values only. The fake agy mimics the real CLI's shapes: `login --no-browser` prints Google's link and
// reads a code; `usage --json` refreshes the sign-in file; `-p` saves an image in the current directory.
const SIGN_IN = (access: string, expiry: string) => JSON.stringify({ auth_method: 'consumer', id_token_email: 'me@example.com', token: { access_token: access, refresh_token: '1//synthetic-refresh', id_token: 'eyJsynthetic', token_type: 'Bearer', expiry } });
const FAKE_AGY = `#!/bin/sh
f="$HOME/.gemini/antigravity-cli/antigravity-oauth-token"
case "$1" in
login)
  printf 'Open: https://accounts.google.com/o/oauth2/auth?client_id=synthetic&state=s\\nCode: '
  IFS= read -r code
  [ "$code" = right-code ] || { echo 'Error: invalid_grant' >&2; exit 2; }
  printf '%s' '${SIGN_IN('ya29.first', '2999-01-01T00:00:00Z')}' > "$f" ;;
usage)
  printf '%s' '${SIGN_IN('ya29.refreshed', '2999-06-01T00:00:00Z')}' > "$f" ;;
-p)
  grep -q refresh_token "$f" && { echo 'lent a refresh token' >&2; exit 9; }
  env | grep -q LEAKED && { echo 'env leaked' >&2; exit 9; }
  case "$2" in *owl*) printf '\\211PNG\\r\\n\\032\\nxx' > image-1.png; printf 'not an image' > notes.png ;; *) echo 'you are not signed in' >&2; exit 1 ;; esac ;;
esac
`;

async function setup() {
  const dir = await mkdtemp(join(tmpdir(), 'gemini-local-test-'));
  const agyPath = join(dir, 'agy');
  await writeFile(agyPath, FAKE_AGY); await chmod(agyPath, 0o700);
  let saved: string | null = null;
  const credentialStore: CredentialStore = { read: async () => saved, write: async v => { saved = v; } };
  const tempDirectory = join(dir, 'tmp');
  const client = createGeminiClient({ appName: 'Test', namespace: 'test', agyPath, credentialStore, storageDirectory: join(dir, 'locks'), tempDirectory });
  return { client, tempDirectory, stored: () => saved, put: (v: string) => { saved = v; } };
}

test('a pasted code signs Gemini in, keeps the sign-in, and leaves no home behind', async () => {
  const { client, tempDirectory, stored } = await setup();
  const { url } = await client.beginSignIn();
  assert.equal(url, 'https://accounts.google.com/o/oauth2/auth?client_id=synthetic&state=s');
  await assert.rejects(client.beginSignIn(), (e: GeminiError) => e.code === 'busy');
  assert.deepEqual(await client.completeSignIn('right-code'), { connected: true, account: { label: 'me@example.com' } });
  assert.match(stored() ?? '', /ya29\.first/);
  assert.deepEqual(await readdir(tempDirectory), []);
});

test('a wrong code is refused with fixed text', async () => {
  const { client, tempDirectory } = await setup();
  await client.beginSignIn();
  await assert.rejects(client.completeSignIn('wrong'), (e: GeminiError) => e.code === 'auth-failed' && !e.message.includes('invalid_grant'));
  assert.deepEqual(await client.status(), { connected: false });
  assert.deepEqual(await readdir(tempDirectory), []);
});

test('an image run gets only the access token, refreshes a near-expired sign-in first, and returns only real images', async () => {
  const { client, tempDirectory, stored, put } = await setup();
  process.env.LEAKED_SECRET = 'x';
  try {
    put(JSON.stringify({ version: 1, signIn: SIGN_IN('ya29.old', '2000-01-01T00:00:00Z') }));
    const { images } = await client.generateImages({ prompt: 'a small owl', n: 2 });
    assert.equal(images.length, 1);
    assert.equal(images[0]!.mime, 'image/png');
    assert.match(stored() ?? '', /ya29\.refreshed/);
    assert.deepEqual(await readdir(tempDirectory), []);
  } finally { delete process.env.LEAKED_SECRET; }
});

test('a failed run maps to a fixed reason, and no sign-in means sign in again', async () => {
  const { client, put } = await setup();
  await assert.rejects(client.generateImages({ prompt: 'an owl' }), (e: GeminiError) => e.code === 'reconnect-required');
  put(JSON.stringify({ version: 1, signIn: SIGN_IN('ya29.ok', '2999-01-01T00:00:00Z') }));
  await assert.rejects(client.generateImages({ prompt: 'a cat' }), (e: GeminiError) => e.code === 'reconnect-required');
});

test('a missing agy says so', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'gemini-local-test-'));
  const client = createGeminiClient({ appName: 'Test', namespace: 'test', agyPath: join(dir, 'nope'), credentialStore: { read: async () => null, write: async () => {} }, storageDirectory: join(dir, 'l'), tempDirectory: join(dir, 't') });
  await assert.rejects(client.beginSignIn(), (e: GeminiError) => e.code === 'not-installed');
});

test('sign-in documents: a stand-in carries no refresh or identity token; images are sniffed', () => {
  const real = SIGN_IN('ya29.a', '2026-12-11T05:00:00Z');
  assert.ok(validSignIn(real));
  assert.ok(!validSignIn('{"token":null,"auth_method":"oauth"}'));
  const lent = standInSignIn(real);
  assert.ok(!lent.includes('refresh') && !lent.includes('eyJsynthetic'));
  assert.equal(JSON.parse(lent).token.expiry, '2999-01-01T00:00:00Z');
  assert.equal(JSON.parse(lent).id_token_email, 'me@example.com');
  assert.equal(imageMime(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])), 'image/png');
  assert.equal(imageMime(new TextEncoder().encode('not an image')), undefined);
});
