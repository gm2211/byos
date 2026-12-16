# @byos/gemini-local

A **Node-only** client for Gemini on a Google AI Pro or Ultra plan. Every call to Google is made by Google's own, unmodified Antigravity CLI (`agy`), installed for the user who runs the app. This package does three things around it:

- signs the CLI in,
- keeps its sign-in in the macOS Keychain,
- lends that sign-in to each run in a private throwaway HOME.

It never calls a Google endpoint itself. It is the CLI's image tool, not a chat backend: Antigravity's terms keep the sign-in inside Antigravity's own agent loop. For chat, use `gemini()` from `@byos/providers` with a Gemini API key.

```ts
import { createGeminiClient, GeminiError } from '@byos/gemini-local';

const gemini = createGeminiClient({ appName: 'My Local App', namespace: 'my-local-app' }); // Keychain item byos.gemini.my-local-app

const { url } = await gemini.beginSignIn();      // show the link; Google then shows a code
await gemini.completeSignIn(pastedCode);          // { connected: true, account: { label: 'you@gmail.com' } }
const { images } = await gemini.generateImages({ prompt: 'a small owl icon', n: 1, size: '1024x1024' });
await gemini.disconnect();
```

## Sign-in

- `beginSignIn()` runs `agy login --no-browser` in an empty private HOME and returns the `accounts.google.com` link the CLI prints.
- `completeSignIn(code)` writes the code to the CLI's stdin. When the CLI succeeds, the sign-in it wrote (`~/.gemini/antigravity-cli/antigravity-oauth-token` under that HOME) moves into protected storage and the HOME is deleted.
- A second `beginSignIn` while one is open fails with `busy`. `cancelSignIn()` ends it.
- The CLI waits about five minutes for the code, and the HOME is removed when it gives up.

## Images

`generateImages({ prompt, n 1-4, size?, model?, timeoutMs?, signal? })` runs `agy -p` in an empty working directory. Its HOME holds a stand-in sign-in: the access token, an expiry the CLI never reaches, and no refresh or identity token. That run reads a prompt anyone may have written, so the most it can leak is a token that is good for under an hour.

- A sign-in within 20 minutes of its expiry is refreshed first by `agy usage --json`. That call carries no prompt and is the only run lent the real sign-in. What it leaves goes back into storage, under a process lock.
- Only files that start like a PNG, JPEG, GIF or WebP come back.
- Nothing either run leaves is kept.
- Runs are serialized per client.
- `agy` gets only `PATH`, `HOME` and `LANG` from the environment.

## Errors and storage

- **Errors:** every failure is a `GeminiError` with a fixed `code` and message: `not-installed`, `auth-failed`, `not-eligible`, `reconnect-required`, `no-image`, `timeout`, `unavailable`, `canceled`, `busy` or `storage-unavailable`. A message never includes what Google or the CLI said.
- **Eligibility:** Google may ask a new account to verify itself (`not-eligible`). That is resolved at accounts.google.com, not here.
- **Storage:** Keychain service `byos.gemini.<namespace>`, account `sign-in-v1`. This is macOS only; inject `credentialStore` elsewhere. Lock files hold only a process ID.

## Not verified live

The tests use a synthetic `agy`. They pin the CLI's arguments and file shapes as seen in December 2026, not Google's acceptance of any account.
