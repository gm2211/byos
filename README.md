# BYOS — bring your own subscription

Reusable on-device, local and browser-owned AI connections for applications that let people use their own models, subscriptions or API keys. The kit owns provider behavior; each application owns its branding, storage namespace, session binding, provider choices, and policy gates.

## Start here

```sh
git clone https://github.com/gm2211/byos.git
cd byos
npm ci
npm run check
```

Node 22.23.2 or newer is required. One locked workspace builds and tests all packages in dependency order. `npm run check` also verifies the reviewed TLS engine hashes and consumer vendoring tests. GitHub Actions runs the same gate.

| Package | Purpose |
| --- | --- |
| `@byos/chatgpt-local` | Official ChatGPT plan sign-in for local Node apps; Keychain and direct HTTPS, no tunnel |
| `@byos/claude-local` | Claude Pro/Max subscription sign-in for local Node apps; Keychain, loopback OAuth with a paste-code fallback, direct HTTPS |
| `@byos/grok-local` | Grok (xAI SuperGrok) subscription sign-in for local Node apps; device-code OAuth, Keychain, direct refresh against `auth.x.ai` |
| `@byos/gemini-local` | Gemini on a Google AI Pro/Ultra plan for local Node apps, through Google's unmodified Antigravity CLI (`agy`): paste-code sign-in, Keychain, image generation only (chat uses `gemini()` with an API key) |
| `@byos/mlx-local` | On-device inference for local Node apps on Apple silicon Macs: MLX models and Apple Intelligence through a bundled Swift helper (Skim's engine) |
| `@byos/core` | Framework-free credential vault, effort store, model cache, provider contract, credential mode (subscriptions, API keys, or both); `ByosCore` Swift package for iOS/macOS in `packages/core/swift` |
| `@byos/commands` | Framework-free command palette (⌘K): registry, ranking, keyboard rules, Ask flow, standard AI commands, plain DOM renderer |
| `@byos/providers` | Browser provider adapters (Claude, Grok, Gemini with an API key, Groq, OpenRouter, Hugging Face; including Claude Pro/Max paste-code sign-in and Grok subscription refresh) plus credential-free on-device catalog and native bridge adapters |
| `@byos/react` | Optional components and headless hooks; localized strings and scoped CSS tokens |
| `@byos/browser-tls` | Verified TLS inside the browser for fixed OpenAI routes, the Grok token refresh and the Claude token exchange/refresh |
| `@byos/codex` | ChatGPT adapters for the browser: `chatgpt()` is the default, with the device-code sign-in over browser TLS first (no paste) and the official Sign in with ChatGPT (`chatgptPlan`, pasted callback, no relay) as the fallback; both adapters are also exported alone |
| `@byos/server` | Bounded ciphertext relay, provider device-code broker, Claude token relay, and identity-only website OIDC helper |

The shared React UI includes the command palette (`CommandPaletteProvider`), identity-only Sign in with ChatGPT, subscription sign-in, the AI pill and quick-settings panel, and searchable model/effort fields. Applications supply account metadata, callbacks, localized strings, and theme tokens.

Run `npm run example` for the synthetic, provider-free React customization playground.
Each package README documents its API. [Customization recipes](docs/customization.md) cover branding, localization, persistence, provider selection, cookie/header sessions, and updates.

## Use Gemini in a browser or iPhone app

Both paths take the user's own Gemini API key (aistudio.google.com/apikey). The key goes only to `generativelanguage.googleapis.com`, in the `x-goog-api-key` header and never in a URL.

- **A web-based app** (a site, or an iPhone app that is a web view): `gemini()` from `@byos/providers`. Google's host answers browser origins, so the page calls it directly.
- **A native Swift app** (iOS 16 or macOS 13 and later): `GeminiClient` in the `ByosCore` Swift package (`packages/core/swift`). It needs no CLI, no Mac and no server. The app keeps the pasted key in a `KeychainTokenStore`. See [Gemini in a native iPhone app](docs/customization.md#gemini-in-a-native-iphone-app).
- **Chat:** live model list, streaming, effort levels and Google web search, through the Gemini API's own routes. (`endpointFor('gemini', key)` gives the OpenAI-compatible ones; they have no web search.) The Swift and TypeScript versions check the same vectors, so their request shapes and messages match.
- **Images:** `generateGeminiImages(key, { prompt, n, aspectRatio })` in TypeScript, `GeminiClient.images(prompt:n:model:aspectRatio:)` in Swift. Both make Nano Banana images through `generateContent`.
- **Billing:** charged to the key's Google Cloud project. A Google AI Pro or Ultra plan's monthly Developer Program credits apply there.
- **Why not a plan sign-in:** Google offers none for third-party apps on Pro. Ultra's partner pilot is not open to other apps. A Google AI plan sign-in can't be used by a third-party app, and reusing Antigravity's sign-in outside its own CLI breaks Antigravity's terms.
- **On a Mac:** to use the plan itself with no key, see `@byos/gemini-local`.

Tests are synthetic; live Google acceptance is unverified.

## On-device models

`@byos/providers` includes Local (Embedded), On-device (MLX), and Apple Intelligence. These are credential-free execution options, not subscription services. `onDeviceProvidersFor` exposes only providers explicitly supported by a native application binding; browser and hosted-server runtimes receive an empty list. Existing browser provider defaults do not change.

`createOnDeviceProvider` adapts a host's local model discovery, readiness and streaming implementation. For local Node apps on Apple silicon Macs, `@byos/mlx-local` is a ready bridge: it runs MLX models and Apple's on-device model through the `byos-mlx` Swift helper (the engine Skim ships), with model download and management. BYOS does not bundle llama.cpp. Other native apps supply their own engine/IPC bridge, or drive `byos-mlx` over its documented protocol, and perform hardware, OS, model-download and readiness checks. Merely running a web app on a Mac does not grant a native bridge. No hosted inference endpoint or cloud fallback is used. See [native binding recipe](docs/customization.md#on-device-models).

## Use a Claude Pro/Max subscription locally

`@byos/claude-local` signs a user into their Claude subscription (OAuth + PKCE, loopback callback with a paste-code fallback), keeps the tokens in the macOS Keychain and calls `api.anthropic.com` directly. Claude subscription sign-in is supported; see the [package README](packages/claude-local/README.md) for the flow, headers and limits. For an API key instead, use `claude()` from `@byos/providers`.

### In the browser

A web app can offer the same Claude sign-in with no Node process. `claude({ subscription })` from `@byos/providers` adds a paste-code sign-in (`beginClaudeSignIn` / `completeClaudeSignIn`, rendered by `PasteCodeSignIn` in `@byos/react`): the user approves on claude.ai, which shows a code to paste back. Inference goes browser to `api.anthropic.com` with a Bearer token, which Anthropic allows from pages. Anthropic's OAuth *token* endpoint does not allow browser origins (CORS), so the authorization-code exchange and each refresh grant go through the host's fixed-destination relay, `createClaudeTokenRelay` from `@byos/server`. The relay forwards only those two validated grant shapes to `platform.claude.com/v1/oauth/token`, returns a filtered response, and neither stores nor logs anything. The relay therefore sees the grants in transit; disclose that in the UI. A live end-to-end sign-in has not been verified against Anthropic's paste-code redirect; treat it as unverified until a host has done it. See the [recipe](docs/customization.md#claude-subscription-in-a-browser-app).

## Use ChatGPT without the browser TLS tunnel

For a local app, use `@byos/chatgpt-local`. It implements the official [Sign in with ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source) flow and calls `https://api.openai.com/v1/responses` directly from the user's local Node process. No Codex executable, API key, custom TLS engine, WASM, or ciphertext relay is required.

```sh
npm run example:chatgpt
```

Open the printed loopback URL, choose **Continue with ChatGPT**, authorize plan usage, select a model, and send a prompt. The example uses macOS Keychain and fails clearly if protected credential storage is unavailable. It never imports your Codex login. Other platforms need an explicitly supplied protected credential-store implementation; they do not silently fall back to plaintext files.

Eligible Plus/Pro users share their existing plan allowance. A successful connection is not proof of inference: wait for a completed response. Local personal/open-source usage follows OpenAI's current eligibility rules; paid or remotely hosted applications need the applicable OpenAI approval. The independently authored adapter does not include the noncommercial Sign in with ChatGPT DevKit.

Use the [local package API](packages/chatgpt-local/README.md) for a consumer binding. Keep tokens inside the local runtime; expose only account metadata, model choices, optional generation activity metadata, and requested results to the UI. Existing `@byos/codex` browser integrations retain their previous transport and can migrate separately.

For a website, `@byos/codex` `chatgptPlan` runs the same official flow in the page (approved by Giulio, 2026-11-20). OpenAI redirects only to `http://127.0.0.1:1455/auth/callback`, which a website cannot listen on, so the person copies that page's address back into the app (`PasteCodeSignIn` from `@byos/react`). The code exchange, refresh, model list and Responses calls go from the browser straight to `auth.openai.com` and `api.openai.com`; no relay, TLS engine or host server is involved, and the credential stays in the site's browser vault. The pasted text can be the address itself or the text of the browser's "can't connect" page; `PasteCodeSignIn` takes a `guide`, connects on paste (`submitOnPaste`) and offers a one-click clipboard button (`onPasteFromClipboard`). OpenAI rejects any `redirect_uri` that is not a `127.0.0.1` loopback for this client (checked 2026-11-20: an https callback returns `invalid_authorize_request`), so a website cannot receive the redirect itself; a native app listens on the loopback port instead. Tests are synthetic: they do not show OpenAI accepts a live sign-in from any given origin, and hosted use still follows OpenAI's eligibility rules. See [customization](docs/customization.md#chatgpt-plan-sign-in-in-the-browser).

**Default for websites: `chatgpt()` (Giulio, 2026-11-21).** It offers the device-code sign-in first: the person types a short code on chatgpt.com and nothing is pasted back. That path reuses the Codex client's sign-in over browser-owned TLS through the host's ciphertext relay (`createCodexRelay`), so the relay sees only ciphertext. It worked end to end on tracked.cc on 2026-11-21. OpenAI could turn it off for third parties at any time, and some accounts must first allow device code sign-in in ChatGPT Settings > Security, so `chatgpt()` keeps the official `chatgptPlan` paste flow one click away and stays available when the host has no relay. Each saved credential goes to the adapter that made it. See [customization](docs/customization.md#chatgpt-in-the-browser-default).


## Website Sign in with ChatGPT

`@byos/server` and `@byos/react` include a website OIDC identity flow and presentation. OpenAI currently offers website Sign in with ChatGPT to selected commercial partners; the helper stays disabled until the application supplies its provisioned `oaiapp_` client ID and exact callback URL. This signs the person into the application only. It does not connect a ChatGPT plan or grant model access. See the [server contract](packages/server/README.md#sign-in-with-chatgpt-website-identity).

## Consume a pinned revision

Packages are not published to npm. npm does not support installing a package subdirectory using a GitHub `#main&path:` dependency. Vendor a reviewed commit using `scripts/vendor.mjs`, or use local `file:` dependencies on a checkout built with `npm run build`.

```sh
# TypeScript/React application. Only the named BYOS directories are replaced.
node scripts/vendor.mjs --source . --ref "$(git rev-parse HEAD)" --mode packages \
  --out /path/to/app/shared --packages core,providers,react,browser-tls,server \
  --name-prefix byos- --revision /path/to/app/shared/BYOS_REVISION --engine omit

# Application with no frontend build: one browser ES module plus reviewed WASM.
# Add react to also bundle React, the shared UI, and byos.css (mount with createElement/createRoot).
node scripts/vendor.mjs --source . --ref "$(git rev-parse HEAD)" --mode bundle \
  --out /path/to/app/static/vendor/byos --packages core,providers,codex,browser-tls,react \
  --engine include
```

Use a full commit SHA for reproducible updates. The utility exports committed source, includes transitive local dependencies, rewrites package links, and validates staged output before replacing managed files. Bundles use the locked esbuild dependency, without runtime npm downloads. TLS engine files are verified against their manifest before copying. Consumer repositories commit the generated output and revision record so production builds need no private GitHub access.

[consumers.json](consumers.json) records the bindings: Jev Polls uses the local ChatGPT package and the core/provider packages (API-key providers, keys in the OS credential store) for draft generation; Motive uses TypeScript/React packages and its own reviewed engine build; Tracked uses one ES module (including the React UI and its stylesheet) and the kit's reviewed engine. Landgrab uses the core/provider packages with its own browser storage bindings; Trim Lab embeds the core/provider browser bundle in its self-contained pages. Each consumer's sync script exports an immutable kit revision. Application changes stay in their wrappers, never in vendored source.

## Credential boundary

Website identity uses the approved identity-only OpenID Connect flow. The server verifies and discards the ID token, then exposes only verified identity claims to the application; OAuth access and refresh tokens are neither requested for use nor retained. The application creates its own first-party session. This identity flow is separate from ChatGPT plan usage.

For `@byos/chatgpt-local`, credentials live in the user-owned local process and OS credential store. Its HTTPS requests go straight to official OpenAI endpoints. UI routes must be loopback-only, verify Host/Origin, protect mutations against CSRF, and never return tokens. This path is not a credential proxy for a hosted multi-user application.

For existing browser adapters, provider credentials live in the browser. For providers whose existing device-code flow uses a disclosed initial exchange, the broker returns the token once and never persists or logs it; later model requests go directly from browser to provider. Manual token import never calls the application's backend.

Grok refresh grants never go through a plaintext host relay: the browser sends them inside browser TLS to `auth.x.ai` through the ciphertext `xai-auth` destination, and Node or native clients call `auth.x.ai` directly. The Grok device-code broker is the existing one-time handshake exception. `@byos/core` holds the xAI OAuth constants and synthetic conformance vectors (`packages/core/conformance/xai-oauth.json`); live xAI behavior is unverified.

Claude is the one documented exception to "a provider token never touches the site's server": Anthropic's token endpoint blocks browsers, so the authorization-code exchange and each refresh grant pass through the host's fixed-destination token relay (`createClaudeTokenRelay`). The relay neither stores nor logs them, and inference stays browser to Anthropic. The exception was approved on 2026-11-01 and applies only to Claude's two token grants.

Codex uses verified TLS inside the browser for authentication, refresh, model discovery, and inference. The site's relay forwards only bounded ciphertext to fixed destinations (OpenAI, plus `auth.x.ai` only when the site opts into `xai-auth` for the Grok token refresh, and `platform.claude.com` only when it opts into `claude-auth` for the Claude sign-in exchange and refresh); it receives no provider-readable tokens, headers, payloads, or TLS keys. It can observe destination, handshake metadata, timing, sizes, and application session metadata. There is no plaintext fallback or automatic inference replay.

Hosted browser code remains within the user's trust boundary: it can read browser-held values and can change after review. Synthetic regression tests verify lifecycle and transport boundaries; they do not establish current provider policy, browser CORS support, or authenticated live model acceptance. Applications retain their own capability gates and live verification.

## TLS engine provenance

`packages/browser-tls/rust/` owns the Rust source, copied byte-for-byte from the reviewed Motive implementation. `engine/` retains the existing reviewed binary and original source hashes; `npm run check` verifies both. Motive's compatibility paths point to the vendored kit source, so future fixes have one owner.

Run `npm run test:rust` for native security-invariant tests. Rebuild with `npm run build:engine -- /path/to/output` using Rust 1.94.1, LLVM clang/llvm-ar 23.1.0, wasm32-unknown-unknown, and wasm-bindgen CLI 0.2.128. `BYOS_LLVM_PREFIX`, `BYOS_WASM_BINDGEN`, and `BYOS_TLS_TARGET_DIR` customize local tooling. The script writes a new source/artifact manifest only after building. The legacy `motive_browser_tls` filename and virtual source path remain for binary and consumer compatibility. An imported reviewed binary is not evidence of a fresh reproduction on every machine.
