# Customize BYOS without forking it

Keep one small binding layer in each application. Change provider behavior in this kit, then sync the reviewed commit into consumers. Do not edit generated bundles or vendored package source.

## Website Sign in with ChatGPT identity

For an approved website client, use `@byos/server` `createChatGptWebsiteIdentity` and `@byos/react` `SignInWithChatGPT`. This is OpenID identity only: it does not grant ChatGPT plan usage or model access. OpenAI currently limits the website integration to selected commercial partners, so omit the client ID and callback until OpenAI provisions both; the server helper then reports `enabled: false`. Keep this distinct from `@byos/chatgpt-local`, which is Node-only for a user-owned local runtime, and from the browser-owned Codex subscription transport.

Bind the short-lived `{ state, nonce, codeVerifier, expiresAt }` transaction to a random server-generated browser session cookie and implement the transaction store with atomic one-time consumption across instances. The callback uses the exact OpenAI-registered redirect URI. Map verified `{ issuer, clientId, subject }` to a local account under explicit account-linking rules; email equality alone does not prove account ownership. Issue only the host's first-party session. Never store or return OAuth tokens or use this identity token for inference.

The shared React component accepts the host start URL, localized strings, status copy, and a disclosure; it does not own the OAuth flow. Keep copy clear that ChatGPT identity signs into your application while AI plan usage remains a separate capability. See the [server flow and storage contract](../packages/server/README.md#sign-in-with-chatgpt-website-identity) and [React presentation API](../packages/react/README.md#sign-in-with-chatgpt-identity).

## Local ChatGPT plan connections

`@byos/claude-local` is the Claude Pro/Max equivalent: same Node-only shape (app name, Keychain namespace, browser opener), loopback OAuth on `localhost:54134` with `beginPasteSignIn`/`completePasteSignIn` as the fallback. Vendor it with `--packages claude-local --engine omit`. Pair it with `claude()` from `@byos/providers` for API keys; the client itself lists models and generates. For a browser app with no Node process, see [Claude subscription in a browser app](#claude-subscription-in-a-browser-app).

`@byos/grok-local` is the Grok (xAI SuperGrok) equivalent: Node-only, device-code sign-in (`signIn({ onCode })`), Keychain tokens, refresh straight to `auth.x.ai` under a process lock, `run` retries once on a 401. Vendor it with `--packages grok-local --engine omit`; inference stays in `grok()` from `@byos/providers`. For a browser app, see [Grok subscription refresh](#grok-subscription-refresh). Live xAI behavior is unverified.

`@byos/gemini-local` brings in Gemini on a Google AI Pro or Ultra plan. It is Node-only and drives Google's own Antigravity CLI (`agy`, installed for the user), never a Google endpoint directly. `beginSignIn()` returns Google's link, and `completeSignIn(code)` takes the code Google shows. The sign-in moves into the Keychain, and each run gets a private throwaway HOME. `generateImages({ prompt })` lends that run only the access token. It is the CLI's own image tool, not a chat model: Antigravity's terms keep its sign-in inside its own agent loop. Vendor it with `--packages gemini-local --engine omit`. Tests are synthetic; live Google acceptance is unverified.

### Gemini: chat and images with an API key, images with a plan

Chat uses `gemini()` from `@byos/providers` with a Gemini API key from Google AI Studio (pay-as-you-go or Google's free tier). It lists models live, streams chat, honours `webSearch` with Google's own search tool, and is browser-direct like the other key providers. It offers only an `api-key` sign-in on purpose: Google keeps a Pro/Ultra plan sign-in inside its own CLI, so a plan sign-in is never a chat credential, and an app in `subscription` credential mode drops Gemini. The plan sign-in is `@byos/gemini-local`: images only, Mac/Node only, through Google's `agy` CLI. Request shapes for `gemini()` are checked by synthetic tests; no authenticated live Gemini call has been made.

To let a local app connect a plan for images, bind `gemini-local` to the `PasteCodeSignIn` React component through the host's own loopback routes (the browser never holds a token, and the routes must verify loopback peer, Host, Origin and a CSRF token as in the [ChatGPT local example](../examples/chatgpt-local/server.mjs)):

```ts
// Node host, one client per app.
import { createGeminiClient, GeminiError } from '@byos/gemini-local';

const gemini = createGeminiClient({ appName: 'My Local App', namespace: 'my-local-app' });
const failed = (res, error: unknown) => res.status(400).json({ error: error instanceof GeminiError ? error.message : 'Sign-in failed.' });
app.post('/api/gemini/begin', guard, async (_req, res) => {
  try { res.json(await gemini.beginSignIn()); } catch (error) { failed(res, error); } // { url }, or e.g. agy is not installed
});
app.post('/api/gemini/complete', guard, async (req, res) => {
  try { res.json(await gemini.completeSignIn(String(req.body.code))); } catch (error) { failed(res, error); }
});
app.post('/api/gemini/cancel', guard, async (_req, res) => { await gemini.cancelSignIn(); res.json({}); });
```

```tsx
// Browser: the host owns status and the code draft; the component never sees a token.
import { PasteCodeSignIn, type PasteCodeStatus } from '@byos/react';

const post = (path: string, body?: unknown) =>
  fetch(path, { method: 'POST', headers: { 'content-type': 'application/json', 'x-csrf-token': csrfToken }, body: JSON.stringify(body ?? {}) });

function GeminiPlanSignIn({ onConnected }: { onConnected: () => void }) {
  const [status, setStatus] = useState<PasteCodeStatus>('idle');
  const [code, setCode] = useState('');
  const [error, setError] = useState<string>();
  return (
    <PasteCodeSignIn
      providerName="Google AI plan"
      status={status}
      error={error}
      code={code}
      onCodeChange={setCode}
      onStart={async () => {
        const response = await post('/api/gemini/begin');
        const { url, error: problem } = await response.json();
        if (!response.ok) { setError(problem); setStatus('error'); return; }
        setError(undefined);
        window.open(url, '_blank', 'noopener'); // Google then shows a code
        setStatus('awaiting-code');
      }}
      onSubmit={async pasted => {
        setStatus('exchanging');
        const response = await post('/api/gemini/complete', { code: pasted });
        if (!response.ok) { setError((await response.json()).error); setStatus('error'); return; }
        setCode(''); setError(undefined); setStatus('idle'); onConnected();
      }}
      onCancel={async () => { await post('/api/gemini/cancel'); setCode(''); setError(undefined); setStatus('idle'); }}
    />
  );
}
```

Limits: `beginSignIn` fails with `busy` while another attempt is open, the CLI waits about five minutes for the code, and nothing here can be used for chat; call `generateImages` from the host's own route and send the browser only the image bytes.

`@byos/chatgpt-local` provides a separate Node-only client for official ChatGPT plan usage. Consumer bindings supply the app name, unique Keychain namespace, and browser opener. Keep the client in the local application process and adapt safe status/model/result methods to your UI; never pass its token records through the existing browser `ByosProvider` contract.

See the [package README](../packages/chatgpt-local/README.md) and [local example](../examples/chatgpt-local/server.mjs). The example verifies loopback peer, Host, Origin and CSRF before sign-in, account switching or inference. OAuth uses a separate, one-shot loopback callback with its own state/PKCE validation. Do not weaken normal UI routes to admit OAuth redirects.

`generate({ ..., onProgress })` optionally supplies metadata-only generation activity: observed phases and monotone UTF-16 output character counts, with no prompt, chunks, reasoning or summaries. Token counts are not estimated. Map this to application wording in the consumer binding; accept output only after the promise resolves and count domain items only after application validation. Callback exceptions and promise rejections are ignored without awaiting async observers, and cancellation stops callbacks.

Choose a stable namespace per consumer; it separates account registration, host identity, credentials and refresh coordination. Native macOS Keychain is the default. Inject a protected store for other supported local runtimes. A storage failure is not permission to use plaintext persistence. No token import from Codex, no secret-bearing shell arguments, no automatic provider/billing fallback.

Use package-mode full-SHA vendoring with `--packages chatgpt-local --engine omit`. Browser bundle mode rejects Node-only packages. Enable the new path explicitly; this does not change existing browser provider storage or relay bindings.


**iOS and macOS (Swift).** `ByosCore` has the same plan sign-in natively: a loopback listener on `127.0.0.1` (port 1455, else 54321), the registration kept across sign-outs as OpenAI asks, and refreshes shared between concurrent callers because ChatGPT refresh tokens rotate:

```swift
import ByosCore

let chatgpt = ChatGPTSignIn(appName: "My App",
    store: KeychainTokenStore(service: "com.example.app.chatgpt"),
    registration: KeychainChatGPTRegistrationStore(service: "com.example.app.chatgpt"))
try await chatgpt.signIn { url in presentInAppBrowser(url) } // keep the app in front so the listener stays up
let token = try await chatgpt.accessToken()                  // refreshed with under two minutes left
```

Sign-in checks the callback state, a returning account's client id, the ID token's issuer, audience, nonce and expiry, and that plan usage (`chatgpt.tokens.use.direct`) was granted.

## Gemini in a native iPhone app

A Swift app talks to Gemini with `GeminiClient` from the `ByosCore` package (iOS 16, macOS 13). It needs no CLI, no Mac and no server: the person pastes a Gemini API key from [Google AI Studio](https://aistudio.google.com/apikey), the app keeps it in the Keychain, and requests go from the phone straight to `generativelanguage.googleapis.com`. (A web-based app uses `gemini()` from `@byos/providers` instead.)

```swift
import ByosCore

// Paste the key once, keep it in the Keychain.
let store = KeychainTokenStore(service: "com.example.app.gemini")
store.save(GeminiClient.tokens(forKey: pastedKey))

let gemini = GeminiClient(store: store)
let models = try await gemini.models()   // chat models, newest first
for try await event in gemini.stream(model: models[0].id, turns: [.init(role: .user, content: "Hello")], webSearch: true, effort: "medium") {
    switch event {
    case .text(let text): append(text)
    case .reasoning, .search, .source, .usage, .done: break
    }
}
let pictures = try await gemini.images(prompt: "a small owl", aspectRatio: "16:9") // [GeminiAPI.Image]
```

- **The key store.** `KeychainTokenStore` keeps an `OAuthTokens` value. `GeminiClient.tokens(forKey:)` puts the key in `accessToken` and gives it a far-future expiry, so there is no refresh and no second store. The key is read for every request, so replacing it in Settings applies at once. Skip the store and pass `GeminiClient(apiKey: "...")`, or a closure, if the app keeps keys elsewhere.
- **Where the key goes.** Only in the `x-goog-api-key` header, never in a URL, a body or a message. Errors are scrubbed of it. HTTP redirects are refused, because URLSession would otherwise send that header on to another host.
- **Errors.** Failures are a `GeminiError` with a `status` and a plain sentence that is safe to show. Google answers a bad or expired key with HTTP 400, which `GeminiError` reports as 401: `error.isBadKey` is true, so the app can send the person to Settings. A busy or rate-limited Gemini is asked again, then reported with the same messages as the other providers.
- **Cancelling.** Cancelling the task that reads `stream(...)`, or dropping the stream, cancels the request.
- **Sign-in screens.** The app declares Gemini as `SignInMethod.apiKey(hint:setup:)`, with `GeminiAPI.apiKeyURL` as the setup link. An app in `subscription` credential mode drops it, as on the web.

Limits: the key is billed to its Google Cloud project (a Google AI Pro or Ultra plan's monthly Developer Program credits apply there). A Google AI plan sign-in can't be used by a third-party app, so there is no plan sign-in here. The request shapes and messages are checked by synthetic tests that run the same vectors as the TypeScript adapter (`packages/core/conformance/gemini.json`); no authenticated live Gemini call has been made.

## Claude subscription in a browser app

The OAuth endpoints (authorize `https://claude.com/cai/oauth/authorize`, paste redirect `https://platform.claude.com/oauth/code/callback`, token `https://platform.claude.com/v1/oauth/token`) come from the Claude Code CLI's embedded strings (checked against CLI 2.1.316), are undocumented and can change. Re-check with `strings $(readlink -f $(which claude)) | grep oauth`.

`claude()` is API-key-only until the host passes `subscription`. With it, the provider declares `{ kind: 'pkce', handshakeViaSite: true, completion: 'paste-code' }` before the API-key method, and refreshes the credential (single-flight, cross-tab) near expiry and once after a 401.

```ts
import { beginClaudeSignIn, claude, claudeTokenRelayFetch, completeClaudeSignIn } from '@byos/providers';

const tokenFetch = claudeTokenRelayFetch({ path: '/api/ai/claude/token' }); // same-origin path to the relay
const provider = claude({
  subscription: {
    tokenFetch,
    namespace: 'my-site', // Web Lock name suffix
    readCredential: () => vault.read('claude'),
    saveCredential: value => vault.store('claude', value, vault.persistence('claude')),
  },
});

// Start: open `url` in a new tab and keep `attempt` (20-minute TTL) in host state.
const { url, attempt } = await beginClaudeSignIn();
window.open(url, '_blank', 'noopener');
// Finish with whatever the user pasted; store the result in the vault as the Claude token.
const credential = await completeClaudeSignIn(tokenFetch, attempt, pasted);
vault.store('claude', credential, 'session');
```

Render the paste step with `PasteCodeSignIn` (stateless; the host owns `status`, the `code` draft and callbacks) or hand `AiConnectService.pasteCode` to `AiConnectPanel`. On an error, keep the attempt so the user can paste again; clear the draft on cancel and success. The stored value is the encoded `claude-subscription:` credential; model calls send only its access token.

The host mounts the relay itself, before any global body parser:

```ts
import { createClaudeTokenRelay } from '@byos/server';

const claudeRelay = createClaudeTokenRelay({
  basePath: '/api/ai/claude', // GET /status, POST /token
  allowedOrigins: () => new Set(['https://my-site.example']),
  enabled: () => process.env.CLAUDE_RELAY !== 'false',
  resolveSession: async token => sessions.get(token), // optional; pair with readSession or sessionHeader
  sessionHeader: 'X-My-Session',
});
app.use(claudeRelay.router); // before app.use(express.json())
```

Limits to state in the host's UI and docs: sign-in is paste-code only (no popup or redirect); the host's server sees the code exchange and each refresh, and the tokens in those responses, in transit (it stores and logs nothing); the relay accepts only the Claude Code client's two grant shapes, 4 KiB bodies, same-origin browser calls, 20 requests a minute per account or address and 300 overall; and live acceptance of the paste-code redirect by Anthropic is unverified. `claude({ subscriptionsPaused: true })` still removes the sign-in method and refuses subscription credentials.


**iOS and macOS (Swift).** `ByosCore` has the same paste-back sign-in natively, calling the token endpoint directly with tokens and the attempt in the Keychain:

```swift
import ByosCore

let claude = ClaudeSignIn(
    store: KeychainTokenStore(service: "com.example.app.claude"),
    attempts: KeychainClaudeAttemptStore(service: "com.example.app.claude"))
let attempt = claude.beginOrResume()        // open attempt.authorizeURL; survives suspension and relaunch
try await claude.finish(pasted: text)       // CODE#STATE, a bare code or the callback URL
let token = try await claude.accessToken()  // refreshed with under a minute left
```

A pasted email login code, a code from another attempt, or an empty paste each throw a `ClaudeOAuthError` with its own plain message. The same rules are `readClaudePastedCode` in TypeScript; both run `conformance/claude-oauth.json`.
## Grok subscription refresh

Grok sign-in is a device-code flow whose access token lasts about an hour. To keep it alive, store the encoded credential (not just the access token) and pass `subscription` to `grok()`. The refresh grant goes browser to `auth.x.ai` inside browser TLS, through the ciphertext `xai-auth` destination of the codex relay; it never crosses a plaintext host route.

```ts
import { createCodexTlsFetch } from '@byos/browser-tls';
import { grok, grokCredentialFromDeviceTokens, grokVaultBinding } from '@byos/providers';

// The codex relay must allow the xai-auth destination: createCodexRelay({ destinations: ['auth', 'responses', 'xai-auth'], ... }).
const codexFetch = createCodexTlsFetch({ /* relayBasePath, engine, session binding as for Codex */ });
const provider = grok({
  subscription: {
    tokenFetch: codexFetch,
    namespace: 'my-site', // Web Lock name suffix
    ...grokVaultBinding(vault, 'grok'), // readCredential / saveCredential over a core vault
  },
});

// After the device-code broker returns tokens, store the whole record so the refresh grant is kept.
vault.store('grok', grokCredentialFromDeviceTokens(status.tokens), 'session');
```

Use your own `readCredential`/`saveCredential` instead of `grokVaultBinding` if the vault holds the record as one string. The Node equivalent (Keychain, device-code sign-in, direct `auth.x.ai`) is `@byos/grok-local`. Limits: whether xAI rotates refresh tokens is unconfirmed (refresh is single-flight either way); a 403 is never retried because some SuperGrok tiers answer 403 while signed in; a refresh answered 400 or 401 asks the user to reconnect, any other failure keeps the current access token until it expires. Live xAI behavior is unverified.

**iOS and macOS (Swift).** `ByosCore` has the same flow natively, calling `auth.x.ai` directly with tokens in the Keychain:

```swift
import ByosCore

let grok = XAISignIn(store: KeychainTokenStore(service: "com.example.app.xai"))
let start = try await grok.begin()       // show start.userCode; open start.pageToOpen
try await grok.complete(start)           // polls through pending, slow_down and dropped connections
let token = try await grok.accessToken() // refreshed when under 5 minutes are left; nil when signed out
```

A refresh answered 400 or 401 clears the store and throws `XAIOAuthError.signInExpired`; any other failure keeps the current token while it still works. The parsers (`XAIOAuth.parseTokenResponse`, `parseDeviceStart`, `classifyPollError`, `classifyRefreshFailure`) run the same `conformance/xai-oauth.json` vectors as the TypeScript ones.

## Storage and session lifetime

Use a stable, unique prefix for each application sharing an origin. Preserve existing prefixes during updates so saved accounts keep working. Credentials default to session-only storage; remember them only after an explicit user choice.

```ts
import { createCredentialVault, createEffortStore, createModelCatalogCache } from '@byos/core';

const namespace = 'my-app-ai-';
const vault = createCredentialVault({ prefix: `${namespace}credential:` });
const efforts = createEffortStore({ prefix: `${namespace}effort:` });
const models = createModelCatalogCache({ prefix: `${namespace}models:` });

vault.store('openrouter', userProvidedToken, remember ? 'browser' : 'session');
// Replacing a token clears the previous account's refresh grant.
vault.clear('openrouter');
```

Each store accepts injected storage for testing or a host-specific browser adapter. The vault is browser-only; never import user tokens into a server binding or send them with application tool requests.

## Provider choices and model behavior

Choose providers explicitly in the application. The kit exports adapters; it does not choose a product's enabled services. Preserve policy/capability gates independently from whether an account is signed in.

```ts
import { openrouter, grok } from '@byos/providers';

const providers = {
  openrouter: openrouter({ appTitle: 'My App' }),
  grok: grok(),
};
const selectedProvider: keyof typeof providers = 'grok';
const provider = providers[selectedProvider];
// grok() has provider id 'xai'; key the vault by the adapter id, not the local map key.
const credential = vault.read(provider.id);
const catalog = await provider.listModels(credential, signal);
for await (const event of provider.stream(credential, {
  model: selectedModel,
  messages,
  signal,
})) {
  if (event.type === 'text') appendText(event.text);
}
```

Model discovery and inference go directly from the browser to the selected provider. Pass cancellation through both; abandoning an iterator cancels its response reader. Keep tool orchestration and product-specific prompts in the browser application. Sign-in is a separate flow: `grok()` enables its site-assisted device-code handshake by default (`handshakeViaSite: true`), while its model requests remain browser-direct. Do not add a backend inference relay.

## Subscriptions, API keys, or both

Each application picks a credential mode, one setting that governs every surface:

| Mode | Offers | Hides |
| --- | --- | --- |
| `subscription-and-api-key` (default) | plan sign-ins and API key fields | nothing |
| `subscription` | plan sign-ins (device code, PKCE, pasted subscription token) | every API key field; key-only providers |
| `api-key` | API key fields | plan sign-ins; sign-in-only providers |

Credential-free providers (on-device models, `signIn: []`) stay in every mode.

**Web.** Filter the provider list, render the panel in that mode, and guard request paths so a key saved under an earlier mode is never sent:

```ts
import { assertCredentialAllowed, providersForCredentialMode, type CredentialMode } from '@byos/core';
import { AiConnectPanel, CredentialModePicker } from '@byos/react';

const mode: CredentialMode = 'subscription';
const offered = providersForCredentialMode(allProviders, mode); // copies, with only allowed sign-in methods
<AiConnectPanel credentialMode={mode} services={services} selectedId={id} onSelect={setId}/>;
assertCredentialAllowed(mode, storedCredential.kind); // throws CredentialModeError ('api-key' in subscription mode)
```

`CredentialModePicker` is an optional radio group for an admin, developer or settings screen that lets someone change the mode; the host stores the choice.

**iOS and macOS (Swift).** `packages/core/swift` is the `ByosCore` Swift package with the same API and raw values:

```swift
import ByosCore

let mode = CredentialMode(parsing: storedValue, fallback: .subscription)
let offered = mode.providers(allProviders)        // any SignInDeclaring type, or ProviderDescriptor
let showKeyField = mode.allows(.apiKey)
try mode.require(.apiKey)                         // CredentialModeError before a stored key is sent
```

Add it as a local SwiftPM package (a vendored copy lands at `<prefix>core/swift`). Both packages test against `packages/core/conformance/credential-mode.json`, so the web and Swift behavior cannot drift apart.

## Busy providers, rate limits and error messages

Send every cloud request through the busy rules, and show `providerErrorMessage` for any other failure. Raw error bodies never reach the UI.

| Answer | What happens |
| --- | --- |
| 429 with `retry-after`, a usage window, or a reason | Asked again after `max(retry-after, 2s)`, then 6s. A wait over 20s, a closed plan window, or a third 429 fails with a plain message and starts a cooldown (the provider's wait, else 60s). |
| 429 with only `"Error"` and no headers | Claude turning the request down: returned as is, no retry, no cooldown. |
| 503 or 529 (overloaded) | Asked again the same way; then "X is overloaded right now". No cooldown. |
| A dropped connection | Asked again on a fresh one after 0.5s, then 2s. |
| Background lane | Never retried, and stops at once during any cooldown, so prefetch work cannot crowd out the reader. |

```ts
import { ProviderBusyError, providerErrorMessage, sendRetryingWhenBusy } from '@byos/core';

const claude = { name: 'Claude', credential: 'subscription', sharedLimitNote: 'Claude.ai and Claude Code count toward the same limit.' } as const;
try {
  const response = await sendRetryingWhenBusy(() => fetch(url, init), { provider: claude, lane: 'foreground' });
  if (!response.ok) throw new Error(providerErrorMessage(claude, response.status, await response.text(), response.headers));
} catch (error) {
  if (error instanceof ProviderBusyError) show(error.message); // "You've reached your Claude plan's usage limit. It resets at 3:00 PM. ..."
}
```

```swift
import ByosCore

let claude = BusyProvider(name: "Claude", credential: .subscription)
let (data, response) = try await sendRetryingWhenBusy(request, provider: claude, lane: .foreground) // throws ProviderBusyError
if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
    throw MyError(ProviderErrors.message(claude, status: http.statusCode, body: data))
}
```

Both packages test against `packages/core/conformance/provider-busy.json`.

## Request shaping and lanes

Build Claude and ChatGPT-plan bodies with the shared rules instead of by hand. Each one is a fix for a failure Skim hit: a `temperature` field 400s on Claude 4.7+ and the 5-series; a 5-series model can spend a small `max_tokens` on thinking and return nothing; a subscription token without the Claude Code block gets a bare 429; ChatGPT plan usage rejects sampling fields and is only finished at `response.completed`.

```ts
import { ChatGPTResponsesStream, requestPacer, shapeChatGPTBody, shapeClaudeBody } from '@byos/core';

const claudeBody = shapeClaudeBody({ model, messages, instructions, subscription: true, maxTokens: 850 });
const chatgptBody = shapeChatGPTBody({ model, instructions, turns });
const stream = new ChatGPTResponsesStream('My App');
for (const line of lines) if (stream.consume(line)) break;
const answer = stream.finish(); // throws ChatGPTResponseError with a sentence to show

// Background work (ratings, digests) waits while the person's own request is in flight.
await requestPacer.run('background', () => sendRetryingWhenBusy(send, { provider, lane: 'background' }));
```

```swift
let body = ClaudeRequest.body(model: model, messages: messages, instructions: instructions, subscription: true, maxTokens: 850)
var stream = ChatGPTResponses.Stream(appName: "My App")
let answer = try await RequestPacer.shared.run(.foreground) { try await send(body) }
```

Both packages test against `packages/core/conformance/request-shaping.json`.

## On-device models

Keep execution location separate from subscription sign-in. Embedded models, MLX and Apple Intelligence need no account or token. Use the native catalog only for a user-owned application runtime with installed engine bindings:

```ts
import { createOnDeviceProvider, onDeviceProvidersFor } from '@byos/providers';

// Inject this from the trusted native host, not from its user-agent string.
const runtime = { kind: 'native' as const, supportedProviders: ['mlx'] as const };
const options = onDeviceProvidersFor(runtime);
const provider = createOnDeviceProvider('mlx', {
  runtime,
  bridge: {
    availability: () => nativeModelService.readiness,
    listModels: signal => nativeModelService.listModels(signal),
    stream: request => nativeModelService.stream(request),
  },
});
const status = provider.availability();
if (status.available) {
  const models = await provider.listModels(signal);
  for await (const event of provider.stream({ model: models[0].id, messages, signal })) {
    if (event.type === 'text') appendText(event.text);
  }
}
```

On an Apple silicon Mac, a local Node app can skip writing the service: `@byos/mlx-local` supplies the `mlx` and `foundation-models` bridges, model downloads and status (see its README).

```ts
import { createMlxLocal } from '@byos/mlx-local';

const local = createMlxLocal({ modelsDir }); // modelsDir is optional; share it between apps to share downloads
await local.status();
const provider = local.provider('mlx');      // same OnDeviceProvider as above
```

Otherwise the `nativeModelService` is supplied by the application. It must execute locally and honor cancellation. Use your llama.cpp binding for `local`, MLX binding for `mlx`, and Foundation Models binding for `foundation-models`. Readiness must reflect actual hardware/OS support, model installation, and feature enablement; a user-agent or provider ID is not evidence of availability. Apple Intelligence bindings should refresh status from `SystemLanguageModel.default.availability`. Keep platform model catalogs and download UX in the host.

For browser or hosted-server apps, pass `{ kind: 'browser', supportedProviders: [] }` or `{ kind: 'server', supportedProviders: [] }`. Both return no on-device options and reject discovery/inference even when a bridge is supplied. A future browser engine needs a separate explicit capability contract; this native adapter does not enable it. Existing browser subscription/API adapters keep their credential and transport boundaries. Do not route native prompts to a hosted service or silently switch provider/billing when unavailable.

## Brand and localize React controls

Import `@byos/react/styles.css` once, then scope CSS tokens to your application container. `DeviceCodeSignIn`, `SignInWithChatGPT`, `AiPill`, `AiQuickSettingsPanel`, and `AiAccountSettings` accept `className`; `ModelEffortPicker` exposes `classNames.root` and the field, note, and retry classes. Detailed parts and accessible labels have explicit customization props. [React API](../packages/react/README.md) lists every token and localization seam.

```css
.my-app {
  --byos-font: var(--app-font);
  --byos-text: var(--app-text);
  --byos-surface: var(--app-panel);
  --byos-accent: var(--app-accent);
  --byos-on-accent: var(--app-on-accent);
}
```

On mobile, `AiPill` portals its sheet. If the variables are scoped to `.my-app`, use a portal target under that themed ancestor and outside clipped content. A callback state ref supplies the target after mount; this avoids passing `null` to the pill on its first render. The package applies sheet positioning whenever its `sheetQuery` matches, including when the sheet is rendered into a custom portal root.

```tsx
import { useState } from 'react';
import { AiPill, type AiPillProps } from '@byos/react';

function BrandedAiPill(props: Pick<AiPillProps, 'connected' | 'label' | 'onSetup' | 'children'>) {
  const [portalRoot, setPortalRoot] = useState<HTMLDivElement | null>(null);
  return <div className="my-app">
    <div className="my-app-clipped-panel">
      <AiPill connected={props.connected} label={props.label} onSetup={props.onSetup}
        portalContainer={portalRoot ?? undefined} prefix="IA" setupLabel="Configurar IA"
        setupAriaLabel="Configurar inteligencia artificial" ariaLabel="Configuración de inteligencia artificial">
        {props.children}
      </AiPill>
    </div>
    <div className="my-app-ai-portal" ref={setPortalRoot}/>
  </div>;
}
```

For a custom UI or a non-React application, use `core` and provider adapters directly. Do not depend on private CSS selectors when a prop or token exists. `DeviceCodeSignIn` accepts localized strings and product-owned privacy details; keep its credential disclosure accurate for the selected transport.

## Codex transport bindings

The client and server must agree on relay route and authentication mode. The route is an absolute same-origin path, never an arbitrary host or URL. The browser retains TLS keys and OpenAI credentials. In header mode, the browser also sends the application's own session token to the ticket route; cookie mode sends the same-origin cookie. The relay needs that application session to authorize its one-use ticket, but never receives a readable OpenAI credential. Customize labels and the application session boundary, not upstream hosts, certificate validation, or safety limits. The only destination knob is `destinations` on `createCodexRelay`: it defaults to `['auth', 'responses']`, and adding `'xai-auth'` (auth.x.ai:443, tunnel `${basePath}/xai-auth`) lets the browser renew a Grok token with `POST https://auth.x.ai/oauth2/token` inside its own TLS, and adding `'claude-auth'` (platform.claude.com:443, tunnel `${basePath}/claude-auth`) lets it run the Claude Pro/Max code exchange and refresh grant with `POST https://platform.claude.com/v1/oauth/token` inside its own TLS (pass `createCodexTlsFetch(...)` as the Claude token fetch instead of `claudeTokenRelayFetch`). Hosts stay fixed and ciphertext-only; a disabled destination is refused at the ticket (400) and upgrade (403).

Header-based sessions:

```ts
import { createCodexRelay } from '@byos/server';
import { createCodexTlsFetch } from '@byos/browser-tls';

type AppSession = { relaySession: string; expiresAt: number; accountId: string };
declare const appSessionStore: {
  current(): AppSession | null;
  get(relaySession: string): Promise<Pick<AppSession, 'accountId'> | undefined>;
};
const getApplicationSession = () => {
  const session = appSessionStore.current();
  return session ? { session: session.relaySession, expiresAt: session.expiresAt } : null;
};
const resolveApplicationSession = async (relaySession: string) => {
  const session = await appSessionStore.get(relaySession);
  return session ? { ownerKey: session.accountId } : undefined;
};

const codexFetch = createCodexTlsFetch({
  loadEngine,
  relayBasePath: '/api/ai/codex-tunnel',
  getSession: getApplicationSession,
  sessionHeader: 'X-My-App-Session',
  clientLabel: 'My App browser TLS',
});
const relay = createCodexRelay({
  basePath: '/api/ai/codex-tunnel',
  sessionHeader: 'X-My-App-Session',
  resolveSession: resolveApplicationSession,
  allowedOrigins: () => new Set(['https://app.example']),
  enabled: () => applicationCapabilityEnabled,
});
```

Cookie-based sessions omit `getSession` and `sessionHeader` in the browser. The server supplies `readSession` to extract the application's existing signed cookie/session handle and uses the same `resolveApplicationSession` mapping to validate it. Origin checks, account limits, one-use tickets, and revocation checks still apply. The application session is separate from the OpenAI credential; never pass the OpenAI token as the application session.

```ts
import type { IncomingMessage } from 'node:http';

// Use the application's existing signed-cookie parser; return its opaque session handle.
declare const readAndVerifySessionCookie: (cookieHeader: string | undefined) => string | undefined;
const readApplicationSession = (request: IncomingMessage) =>
  readAndVerifySessionCookie(request.headers.cookie);

const relay = createCodexRelay({
  basePath: '/api/ai/codex-tunnel',
  readSession: readApplicationSession,
  resolveSession: resolveApplicationSession,
  allowedOrigins: () => new Set(['https://app.example']),
  enabled: () => applicationCapabilityEnabled,
});
app.use(express.json(), relay.router);
relay.handleUpgrade(httpServer);
// Call relay.close() during shutdown.
```

`@byos/codex` takes the TLS fetch and vault callbacks. Use the application's stable namespace for refresh coordination; preserve the user's selected storage lifetime when saving a rotated token. A caller canceled during shared refresh stops waiting, while the refresh saves any rotated grant for the other callers. Inference is never automatically replayed.

## ChatGPT in the browser (default)

`chatgpt()` from `@byos/codex` is the default ChatGPT provider for a website (Giulio, 2026-11-21). Its `signIn` lists the device-code method first and the official `pkce` paste method second. Show the code sign-in (`startCodexDeviceSignIn` / `pollCodexDeviceSignIn`, rendered by `DeviceCodeSignIn`) when the host's ciphertext relay is on, with a "Use OpenAI's official sign-in instead" action that switches to the paste flow below. When the relay is off, show only the official flow; the provider stays available either way.

```ts
import { chatgpt, chatgptCodeSignInAvailable } from '@byos/codex';

const options = {
  code: { fetch: createCodexTlsFetch({ loadEngine, relayBasePath: '/api/ai/codex-tunnel', clientLabel: 'My App' }), namespace: 'my-app', readCredential, saveCredential, unavailableReason: () => (relayOn ? undefined : 'Code sign-in is off here.') },
  official: { appName: 'My App', namespace: 'my-app', readCredential, saveCredential, onRegistrationReset: () => registration.forgetClientId() },
};
const provider = chatgpt(options);
const offerCode = chatgptCodeSignInAvailable(options);
```

### Let the person pick the sign-in method

OpenAI could withdraw either path, so keep both and let the person pick (Giulio, 2026-12-08). Pass `signInChoice` to the `AiConnectPanel` service with `CHATGPT_SIGN_IN_CHOICES` (same order as `chatgpt().signIn`): the Account tab then shows a "Sign in with" switch (Code (Codex) / OpenAI app sign-in) above only the picked method. Start a new person on `CHATGPT_DEFAULT_SIGN_IN_CHOICE` (the official sign-in, OpenAI's supported path). The switch stays in plain sight because some workspaces and plans refuse the official sign-in on OpenAI's page without sending the person back. `layout: 'advanced'` folds the menu under Advanced instead, for a host whose default rarely fails. Keep the pick with `createSignInChoiceStore`; it holds a key, never a credential.

```ts
import { createSignInChoiceStore } from '@byos/core';
import { CHATGPT_DEFAULT_SIGN_IN_CHOICE, CHATGPT_SIGN_IN_CHOICES } from '@byos/codex';

const choices = createSignInChoiceStore({ prefix: 'my-app-sign-in:' });
const service = {
  provider,
  // ...deviceCode, pasteCode, signedIn, modelSettings
  signInChoice: {
    options: CHATGPT_SIGN_IN_CHOICES,
    selected: choices.read('chatgpt', CHATGPT_SIGN_IN_CHOICES, CHATGPT_DEFAULT_SIGN_IN_CHOICE),
    onSelect: key => { choices.write('chatgpt', CHATGPT_SIGN_IN_CHOICES, key); rerender(); },
  },
};
```

iOS and macOS apps get the same pick from ByosCore: `ChatGPTSignInChoices.all` and `.defaultKey`, `SignInChoiceStore` (UserDefaults), `CodexSignIn` for the code path and `ChatGPTSignIn` for the official one. `CodexSignIn` talks to `auth.openai.com` and the Codex backend directly from the app (no relay: a native app owns its TLS); build requests with `CodexOAuth.responsesRequest` and `CodexOAuth.modelsRequest`, read the stream with `ChatGPTResponses.Stream`. Tests are synthetic.

Both paths save into the same vault slot. `listModels` and `stream` decode the saved credential and route it to the adapter that made it (`chatgptCredentialPath`), so a person connected by either path keeps working when the host flips the relay gate. Disclose that the code path reuses the Codex client's sign-in and that the relay carries only ciphertext. A live sign-in through the code path worked on tracked.cc on 2026-11-21; tests remain synthetic.

## ChatGPT plan sign-in in the browser

`chatgptPlan` from `@byos/codex` is the official Sign in with ChatGPT plan flow for a page, with no relay. Keep the host id and issued client id across sign-outs (OpenAI asks for that); keep the credential in the vault.

```ts
import { beginChatGptPlanSignIn, chatgptPlan, completeChatGptPlanSignIn, createChatGptPlanRegistration } from '@byos/codex';

const registration = createChatGptPlanRegistration({ prefix: 'my-app-chatgpt:' });
const provider = chatgptPlan({
  appName: 'My App', namespace: 'my-app',
  readCredential: () => vault.read('chatgpt'),
  saveCredential: value => vault.store('chatgpt', value, vault.persistence('chatgpt')),
  onRegistrationReset: () => registration.forgetClientId(),
});

// Step 1, on a click: open OpenAI's page and keep the attempt.
const { url, attempt } = await beginChatGptPlanSignIn({ appName: 'My App', hostId: registration.hostId(), clientId: registration.clientId() });
window.open(url, '_blank', 'noopener');
// Step 2: the person approves, lands on a 127.0.0.1 page that cannot load, and pastes its address.
const done = await completeChatGptPlanSignIn(attempt, pastedAddress);
registration.saveClientId(done.clientId);
vault.store('chatgpt', done.credential, 'browser');
```

`completeChatGptPlanSignIn` throws `ChatGptPlanAuthError` with fixed text and a `code`: keep the attempt on `pasted` so the person can paste again, and call `registration.forgetClientId()` on `registration-reset`. Show the step with `PasteCodeSignIn`, with strings that say to copy the address of the page that did not load. Pass `guide`, `submitOnPaste` and `onPasteFromClipboard` so the step is one paste. The adapter sends `store: false`, `stream: true` and no sampling fields; `webSearch` adds OpenAI's `web_search` tool, the one hosted tool plan usage supports. A credential from the device-code `codex()` adapter is not accepted by `chatgptPlan` alone; use `chatgpt()` to accept both. Tests are synthetic and prove request shapes and validation only.

## Update all consumers

1. Change the kit and run `npm run check`.
2. Commit and review the kit PR; retain its full commit SHA.
3. Run each consumer's sync script with the full SHA, using its recorded package/bundle configuration.
4. Build/test the affected consumer bindings and inspect affected UI states.
5. Commit generated files and revision record together. Release each application under its own procedure.

`consumers.json` is the integration inventory. Add new consumers there with selected packages, output mode, engine choice, and revision path. Vigil is the one app not listed: its sidecar links `packages/chatgpt-local` from the BYOS checkout beside it, so it has no recorded revision, and it updates when that checkout is pulled and rebuilt. Successful local builds prove integration; each application still needs its own authenticated/runtime acceptance before claiming a newly enabled provider works.

Codex account discovery and browser TLS headers use `CODEX_CLIENT_VERSION` and
`CODEX_ACCOUNT_CATALOG_URL` from `@byos/core`. Consumers must use that shared URL;
model IDs still come from OpenAI's catalog, without a fixed model allowlist. The
compatibility version is reviewed with stable Codex releases, rather than fetched
from untrusted runtime input. Catalog inclusion is not proof of inference access.
