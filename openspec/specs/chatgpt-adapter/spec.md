# ChatGPT Browser Adapter Specification

## Purpose

`@byos/codex` signs a person in to ChatGPT in the browser and streams answers. The device-code path
uses browser TLS through the ciphertext relay; the official `chatgptPlan` path goes browser to
OpenAI directly.

## Requirements

### Requirement: ChatGPT sign-in offers the code path first with the official fallback

`chatgpt()` SHALL list the device-code sign-in first and the official sign-in as the fallback, SHALL
stay available through the official path when the host has no relay, and SHALL send each stored
credential to the adapter that made it. The device-code path SHALL use the relay with no plaintext
fallback.

- Implementation: packages/codex/src/chatgpt.ts
- Implementation: packages/codex/src/sign-in.ts
- Implementation: packages/codex/src/provider.ts
- Implementation: packages/codex/src/index.ts
- Formal: none (dispatch table covered by native tests)
- Verify: test chatgpt lists the code sign-in first and the official sign-in as the fallback
- Verify: test chatgpt stays available through the official path when the relay is off
- Verify: test chatgpt sends each credential to the adapter that made it
- Verify: test stream: an echoed credential is refused

#### Scenario: A host without a relay

- **WHEN** the host configures no relay
- **THEN** only the official sign-in is offered

### Requirement: ChatGPT plan calls go browser-direct to OpenAI

`chatgptPlan` SHALL register the app once and reuse its client id, check the pasted callback's state
and client id, exchange the code directly with OpenAI, refuse a missing plan grant, refresh an
expiring credential first, retry a 401 once, and send inference straight to `api.openai.com`. Plan
errors SHALL read plainly and never carry the provider's text.

- Implementation: packages/codex/src/plan.ts
- Implementation: packages/codex/src/responses.ts
- Formal: none (protocol checks covered by native tests)
- Verify: test complete: refuses a wrong paste, a wrong nonce, a missing plan grant and a reset registration
- Verify: test stream: goes straight to api.openai.com with a plan-shaped body
- Verify: test stream: a 401 refreshes once and retries; a dead grant asks to reconnect
- Verify: test errors: plan limits read plainly and never carry the provider's own text

#### Scenario: A wrong nonce

- **WHEN** the returned ID token carries another attempt's nonce
- **THEN** sign-in is refused and nothing is saved
