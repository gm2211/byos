# Server Relays Specification

## Purpose

`@byos/server` holds the few host-server pieces the kit needs. Each one is a narrow, reviewed
exception: it never stores or logs a provider grant or token and never echoes upstream text.

## Requirements

### Requirement: The Claude token relay forwards only allowlisted grants

`createClaudeTokenRelay` SHALL forward only the Claude Code client's authorization-code and refresh
grants to the fixed `CLAUDE_TOKEN_URL`, re-serializing only the validated fields, and SHALL return a
filtered response. It SHALL reject every other shape in the documented order before any upstream
call, require a signed-in session when one is configured, rate limit per key and globally, answer
with no-store headers and SHALL NOT log.

- Implementation: packages/server/src/claude-token-relay.ts
- Implementation: packages/server/src/index.ts
- Formal: none (request validation is a finite allowlist covered by native tests)
- Verify: test exchanges and refreshes through the fixed endpoint, re-serializing only the validated grant
- Verify: test rejects in the documented order before any upstream call
- Verify: test rate limits per key, globally, and bounds the bucket table; windows reset
- Verify: test maps upstream outcomes without echoing upstream text
- Verify: test the router serves status and token, with no-store headers and no logging

#### Scenario: Another grant type

- **WHEN** a request carries a grant type other than authorization_code or refresh_token
- **THEN** it is rejected and nothing is sent upstream

### Requirement: The ciphertext relay dials only opted-in destinations

The Codex relay SHALL issue tickets only to a valid site session, SHALL serve only `auth` and
`responses` by default, and SHALL dial each opt-in destination (`xai-auth`, `claude-auth`,
`claude-api`, `grok-api`) only at its fixed host. A ticket issued for one destination SHALL NOT open
another. Base paths SHALL reject external URLs and traversal at construction, and session reader
failures SHALL return a generic 503.

- Implementation: packages/server/src/codex-relay.ts
- Formal: none (destination allowlist covered by native tests)
- Verify: test default relay serves only auth and responses; xai-auth is rejected for tickets and upgrades
- Verify: test a ticket issued for auth cannot open the claude-auth tunnel
- Verify: test claude-api is opt-in and dials only api.anthropic.com
- Verify: test grok-api is opt-in and dials only cli-chat-proxy.grok.com
- Verify: test relay basePath rejects external URLs, traversal, separators, and URL suffixes at construction
- Verify: test a session reader exception returns a generic 503 without leaking its error

#### Scenario: A reused ticket

- **WHEN** a ticket issued for `auth` is used to open the `claude-auth` tunnel
- **THEN** the upgrade is refused

### Requirement: The device-code broker returns bounded safe answers

The device-code broker SHALL accept only bounded opaque attempt ids, bounded finite intervals and
lifetimes, and credential-free HTTPS verification links, keep a safe polling floor, and return fixed
errors instead of provider bodies or network details.

- Implementation: packages/server/src/device-code-broker.ts
- Formal: none (input validation covered by native tests)
- Verify: test device-code start returns safe errors instead of provider bodies or network details
- Verify: test verification links require bounded credential-free HTTPS URLs, including the complete URL
- Verify: test zero provider interval retains the safe three-second polling floor

#### Scenario: A provider error description

- **WHEN** the provider answers device start with an unknown error and description
- **THEN** the broker answers generic copy without the description

### Requirement: Website identity is identity-only

`createChatGptWebsiteIdentity` SHALL stay disabled until an approved client id and exact callback are
configured, SHALL request identity-only scope with a server PKCE transaction against the fixed OpenAI
endpoint, SHALL consume state atomically, validate every ID-token claim and return only verified
identity. It SHALL NOT expose OAuth access or refresh tokens and does not grant plan use.

- Implementation: packages/server/src/chatgpt-website-identity.ts
- Formal: none (claim validation covered by native tests over each claim)
- Verify: test website identity remains disabled until an approved client and exact callback are configured
- Verify: test callback returns only verified identity and never exposes OAuth access or refresh tokens
- Verify: test callback consumes state atomically and rejects wrong browser, wrong state, replay, expiry, and callback URL

#### Scenario: A replayed callback

- **WHEN** the same callback state is presented twice
- **THEN** the second callback is rejected
