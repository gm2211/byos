# Browser Providers Specification

## Purpose

`@byos/providers` holds the browser adapters for Claude, Grok, Gemini, OpenRouter, Groq, Hugging Face
and on-device bridges. Requests go browser to the provider; credentials never enter errors or
diagnostics.

## Requirements

### Requirement: Chat streams send the token only to the provider and redact echoes

The shared chat machinery SHALL send the credential only to the provider's browser-direct host,
stream text, reasoning and usage, cancel the provider stream when the consumer stops early, and
redact a credential echoed in a provider error or model-discovery failure. Provider failures SHALL be
classified without returning provider text.

- Implementation: packages/providers/src/chat.ts
- Implementation: packages/providers/src/sse.ts
- Implementation: packages/providers/src/endpoints.ts
- Implementation: packages/providers/src/catalog.ts
- Implementation: packages/providers/src/providers.ts
- Implementation: packages/providers/src/order.ts
- Implementation: packages/providers/src/index.ts
- Formal: none (covered by native tests with synthetic credentials)
- Verify: test chat streams text, reasoning and usage, and sends the token only to the provider
- Verify: test chat surfaces a provider refusal with its status and redacts an echoed credential
- Verify: test chat cancels provider stream when consumer stops early
- Verify: test model discovery redacts credentials echoed in provider errors
- Verify: test classifyProviderError sorts failures and never returns provider text
- Verify: test orderServices lists subscriptions first, then OpenRouter, Groq, Hugging Face, and a site order wins

#### Scenario: A provider echoes the key

- **WHEN** a provider error body contains the request's API key
- **THEN** the surfaced error has the key redacted

### Requirement: Claude browser adapter uses the plan token boundary

The Claude adapter SHALL build the claude.ai sign-in with S256 PKCE, exchange a pasted `CODE#STATE`
through the host token relay only, offer paste-code sign-in only with a subscription binding, send
plan tokens as Bearer with the OAuth beta and Claude Code system prefix, send plan calls through the
host tunnel when given one while API keys stay on fetch, and retry one 401 after one refresh.

- Implementation: packages/providers/src/claude.ts
- Implementation: packages/providers/src/claude-sign-in.ts
- Formal: none (covered by native tests; shared refresh is modeled under Single-flight credential refresh)
- Verify: test completeClaudeSignIn rejects bad pastes, wrong state, expired attempts and upstream failures with fixed text
- Verify: test claudeTokenRelayFetch posts the same body to the host path and refuses other URLs and unsafe paths
- Verify: test a 401 from /messages forces one refresh and one retry; a second 401 surfaces
- Verify: test Claude plan calls go through the host tunnel when given one; API keys stay on fetch
- Verify: test a paused host refuses encoded subscription credentials

#### Scenario: A browser-access refusal

- **WHEN** Anthropic intermittently refuses browser access for a plan token
- **THEN** the call is retried and the token is not renewed

### Requirement: Grok browser adapter sends only the access token

The Grok adapter SHALL keep encoded credential records, refresh with exactly the two conformance
form headers, share one refresh flight and never overwrite a credential that changed meanwhile, send
only the access token, retry one 401 after a forced refresh but never a 403, and send plan calls to
the Grok CLI endpoint through the host tunnel while API keys stay on api.x.ai.

- Implementation: packages/providers/src/grok-sign-in.ts
- Implementation: packages/providers/src/xai-responses.ts
- Formal: none (covered by native tests; shared refresh is modeled under Single-flight credential refresh)
- Verify: test refreshGrokCredential posts the conformance refresh request with exactly the two form headers
- Verify: test subscription accessToken never overwrites a credential that changed meanwhile
- Verify: test grok() sends only the access token, never the encoded record
- Verify: test grok() listModels retries a 401 once but never a 403; API keys are never refreshed
- Verify: test Grok plan calls go to the Grok CLI endpoint through the host tunnel; API keys stay on api.x.ai
- Verify: test Grok web search reads the stored response back when the stream drops mid-run

#### Scenario: A dropped web-search stream

- **WHEN** a Grok web-search stream drops after the response id arrived
- **THEN** the adapter reads the stored response back instead of failing

### Requirement: Gemini browser adapter keeps the key in a header

The Gemini adapter SHALL send the key only in a header, never echo it in errors (including errors
inside the stream), map the invalid-key 400 to a 401, reject malformed model ids, and follow the
shared vectors for bodies, model lists, streams and images.

- Implementation: packages/providers/src/gemini.ts
- Formal: none (pure mapping checked against shared vectors)
- Verify: test Gemini request body: roles, system, search and the key only in a header
- Verify: test Gemini redacts the key from an error sent inside the stream
- Verify: test Gemini maps its invalid-key 400 to a 401 the UI reads as auth, for both calls
- Verify: test shared vectors: streams

#### Scenario: An invalid key

- **WHEN** Gemini answers 400 for an invalid key
- **THEN** the adapter reports 401 without the key

### Requirement: OAuth sign-in adapters check state and redact secrets

The Hugging Face and OpenRouter sign-ins SHALL use a fresh state and S256 PKCE, reject a callback
whose state does not match, reject redirects on the exchange, redact codes, verifiers and refresh
tokens from errors, and keep a session-mode OpenRouter credential out of `localStorage`.

- Implementation: packages/providers/src/huggingface-sign-in.ts
- Implementation: packages/providers/src/openrouter-sign-in.ts
- Formal: none (covered by native tests)
- Verify: test complete() rejects a callback whose state does not match the stored transaction
- Verify: test Hugging Face OAuth errors redact code and refresh token
- Verify: test OpenRouter PKCE exchange rejects redirects and redacts code and verifier errors
- Verify: test OpenRouter session exchange keeps its credential out of localStorage

#### Scenario: A forged callback

- **WHEN** a callback arrives with a state that was never stored
- **THEN** no code is exchanged

### Requirement: On-device bridges dispatch only in opted-in native runtimes

The on-device catalog SHALL be exposed only to native runtimes that opt in. Browser and server
runtimes SHALL NOT dispatch even when a bridge is injected, readiness SHALL be rechecked before each
dispatch, no credential argument SHALL cross the bridge, and host exceptions SHALL be sanitized.

- Implementation: packages/providers/src/on-device.ts
- Formal: none (covered by native tests)
- Verify: test browser and server runtimes cannot dispatch even when a bridge is injected
- Verify: test bridge readiness is rechecked before each dispatch
- Verify: test models and events flow through a live bridge without a credential argument
- Verify: test host exceptions are sanitized while AbortError remains recognizable

#### Scenario: A bridge in a browser

- **WHEN** a browser runtime is handed an on-device bridge
- **THEN** no request is dispatched through it
