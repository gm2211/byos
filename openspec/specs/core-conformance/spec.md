# Core Conformance Specification

## Purpose

`@byos/core` and its Swift twin `ByosCore` implement provider constants, request shaping, credential
modes and text helpers once per language. Shared JSON vectors in `packages/core/conformance` keep the
two in step, and the vault keeps each site's credentials in its own namespace.

## Requirements

### Requirement: Claude OAuth matches the shared vectors

Both languages SHALL build the Claude authorize URL with S256 PKCE, parse pasted codes (including
`CODE#STATE`, callback URLs and copy artifacts) and reject a state from another attempt, build token
request bodies, keep only the reviewed token-response fields and classify refresh failures exactly as
`conformance/claude-oauth.json` says.

- Implementation: packages/core/src/claude-oauth.ts
- Implementation: packages/core/swift/Sources/ByosCore/ClaudeOAuth.swift
- Formal: none (pure input/output mapping checked against shared vectors in both languages)
- Verify: test PKCE challenge and authorize URL match the vectors
- Verify: test pasted code: a state from another attempt
- Verify: test token request bodies match the vectors
- Verify: test refresh failures classify like the vectors
- Verify: test testPastedCodesMatch
- Verify: test testTokenResponsesAndRefreshFailuresMatch

#### Scenario: A pasted code from an older attempt

- **WHEN** the person pastes a code whose state belongs to another sign-in attempt
- **THEN** the paste is rejected before any token exchange

### Requirement: xAI OAuth matches the shared vectors

Both languages SHALL use the xAI constants and headers, build device-start, poll and refresh requests,
parse token and device responses and classify poll errors and refresh failures as
`conformance/xai-oauth.json` says.

- Implementation: packages/core/src/xai-oauth.ts
- Implementation: packages/core/swift/Sources/ByosCore/XAIOAuth.swift
- Formal: none (pure input/output mapping checked against shared vectors in both languages)
- Verify: test xAI request builders produce the conformance requests
- Verify: test xAI poll errors and refresh failures classify per the conformance vectors
- Verify: test testRequestsMatch
- Verify: test testPollAndRefreshClassificationMatch

#### Scenario: A refresh is refused

- **WHEN** the xAI token endpoint answers a refresh with 400 or 401
- **THEN** the failure is classified as reconnect-required in both languages

### Requirement: Request bodies and streams follow the shared vectors

Both languages SHALL shape Claude Messages and ChatGPT Responses bodies, parse ChatGPT streams and
turn error codes and empty answers into fixed sentences as the shared vectors say.

- Implementation: packages/core/src/claude-request.ts
- Implementation: packages/core/src/chatgpt-responses.ts
- Implementation: packages/core/src/codex-client.ts
- Implementation: packages/core/src/effort.ts
- Implementation: packages/core/src/model-catalog.ts
- Implementation: packages/core/src/provider.ts
- Implementation: packages/core/src/index.ts
- Implementation: packages/core/swift/Sources/ByosCore/ClaudeRequest.swift
- Implementation: packages/core/swift/Sources/ByosCore/ChatGPTResponses.swift
- Implementation: packages/core/swift/Sources/ByosCore/ChatGPTOAuth.swift
- Implementation: packages/core/swift/Sources/ByosCore/CodexOAuth.swift
- Implementation: packages/core/swift/Sources/ByosCore/GeminiAPI.swift
- Implementation: packages/core/swift/Sources/ByosCore/GeminiClient.swift
- Implementation: packages/core/swift/Sources/ByosCore/TokenStore.swift
- Formal: none (pure input/output mapping checked against shared vectors in both languages)
- Verify: test Claude bodies follow the shared vectors
- Verify: test ChatGPT bodies follow the shared vectors
- Verify: test ChatGPT streams follow the shared vectors
- Verify: test effort: saved choice only while supported, then recommendation, then provider default
- Verify: test model cache drops junk ids and a stale list keeps the user selection
- Verify: test testChatGPTStreamsMatchTheVectors
- Verify: test testConcurrentRefreshesShareOneRequest
- Verify: test testBackendRequestCarriesAccountAndCodexHeaders
- Verify: test testTheKeyTravelsOnlyInTheHeader
- Verify: test testStreamsRunTheSharedVectors

#### Scenario: A Gemini key never enters the URL

- **WHEN** ByosCore sends a Gemini request
- **THEN** the API key travels only in the request header

### Requirement: Credential modes filter providers

Both languages SHALL parse credential modes with their defaults, filter providers and sign-in
methods per mode, and refuse an API key in subscription mode with fixed text. A saved sign-in choice
SHALL fall back to the first option when unknown.

- Implementation: packages/core/src/credential-mode.ts
- Implementation: packages/core/src/sign-in-choice.ts
- Implementation: packages/core/swift/Sources/ByosCore/CredentialMode.swift
- Implementation: packages/core/swift/Sources/ByosCore/SignInChoice.swift
- Implementation: packages/core/swift/Sources/ByosCore/SignInMethod.swift
- Formal: none (finite mode table checked against shared vectors in both languages)
- Verify: test providers filter per credential mode as the conformance vectors say
- Verify: test assertCredentialAllowed refuses a key in subscription mode with fixed text
- Verify: test the first option is the default and an unknown saved key falls back to it
- Verify: test testRequireRefusesDisallowedCredentials
- Verify: test testProviderFiltering

#### Scenario: A key in a subscription-only app

- **WHEN** an app in subscription mode is handed an API key
- **THEN** it is refused with fixed text and no provider call is made

### Requirement: The vault separates sites and forgets replaced grants

The credential vault SHALL store each site's credentials under its own validated prefix, reject an
unscoped prefix, work session-only when `localStorage` is unavailable, forget the refresh grant when a
sign-in is cleared or replaced, and roll back when storage refuses a write.

- Implementation: packages/core/src/credential-vault.ts
- Implementation: packages/core/src/storage.ts
- Formal: none (storage state transitions covered by native tests)
- Verify: test vault keeps Motive-compatible keys and separates sites by prefix
- Verify: test storage-backed helpers reject unscoped prefixes
- Verify: test clearing a sign-in also forgets its refresh grant
- Verify: test replacing a sign-in removes its previous refresh grant and preserves old state on write failure

#### Scenario: Two apps on one origin

- **WHEN** two sites with different prefixes save a sign-in on the same origin
- **THEN** neither can read or clear the other's credential

### Requirement: Link health and text polish follow the shared vectors

Both languages SHALL classify link health, hedge deadlines and offline fallbacks, trim degenerate
repetition without ever returning an empty answer for non-empty input, and read model ids as the
names people say, as the shared vectors say.

- Implementation: packages/core/src/link-health.ts
- Implementation: packages/core/src/repetition.ts
- Implementation: packages/core/src/model-names.ts
- Implementation: packages/core/swift/Sources/ByosCore/LinkHealth.swift
- Implementation: packages/core/swift/Sources/ByosCore/RepetitionTrim.swift
- Implementation: packages/core/swift/Sources/ByosCore/ModelNames.swift
- Formal: none (pure functions checked against shared vectors in both languages)
- Verify: test offline fallback follows the vectors
- Verify: test degenerate repetition is trimmed per the shared vectors
- Verify: test a trimmed answer is never empty when the input was not
- Verify: test model ids read as the names people say
- Verify: test testPolicyMatchesTheVectors
- Verify: test testRepetitionTrimMatchesTheVectors

#### Scenario: A looping answer

- **WHEN** a model repeats the same sentence many times
- **THEN** the repetition is trimmed and the answer keeps its first sentences
