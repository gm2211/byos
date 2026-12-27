# Local Runtimes Specification

## Purpose

The `*-local` packages run on the person's own machine (a local Node runtime or a native helper).
They own sign-in for their provider and keep tokens in a protected local store, never in browser
storage, plaintext files that other apps read, command arguments or hosted servers.

## Requirements

### Requirement: Local runtimes keep tokens out of browser storage

No production source in `@byos/chatgpt-local`, `@byos/claude-local`, `@byos/grok-local`,
`@byos/gemini-local` or `@byos/mlx-local` SHALL read or write `localStorage`, `sessionStorage` or
`indexedDB`. An ESLint `no-restricted-globals` / `no-restricted-syntax` rule enforces this.

- Implementation: eslint.config.mjs
- Test-source: lint/project-rules.test.mjs
- Formal: none (structural property enforced by an AST lint rule with failing and passing fixtures)
- Verify: test project rule: local runtimes keep tokens out of browser storage

#### Scenario: A runtime touches localStorage

- **WHEN** a production file in a local runtime references `window.localStorage`
- **THEN** ESLint fails with a message naming this requirement

### Requirement: Local ChatGPT runtime uses the official plan flow safely

`@byos/chatgpt-local` SHALL run the official Sign in with ChatGPT flow with PKCE and state checks
before code exchange, validate every ID-token claim and signature, keep tokens in the OS credential
store with no file fallback, serialize refresh rotation across instances, and accept only completed
responses. Provider errors SHALL NOT disclose bodies, credential-bearing fetches SHALL reject
redirects, and streamed text SHALL be filtered for credentials before any progress callback.

- Implementation: packages/chatgpt-local/src/index.ts
- Implementation: packages/chatgpt-local/src/oauth.ts
- Implementation: packages/chatgpt-local/src/http.ts
- Implementation: packages/chatgpt-local/src/storage.ts
- Implementation: packages/chatgpt-local/src/errors.ts
- Formal: none (protocol checks covered by native tests including adversarial cases)
- Verify: test rejects an invalid signature even when key ID and identity claims match
- Verify: test rejects callback wrong state before code exchange
- Verify: test protected-store failure is redacted and never falls back to a file
- Verify: test separate instances serialize refresh rotation and persist latest complete record
- Verify: test provider errors do not disclose body contents and credential-bearing fetches reject redirects
- Verify: test credentials split across output deltas are rejected before matching progress is emitted

#### Scenario: A truncated stream

- **WHEN** the Responses stream ends before a valid terminal completion
- **THEN** generation fails and partial text is not returned as success

### Requirement: Local Claude runtime signs in and refreshes safely

`@byos/claude-local` SHALL sign in through a loopback redirect or a pasted `CODE#STATE` with PKCE and
reject a wrong state, refresh an expired token with the rotated replacement, retry a 401 once after a
forced refresh, clear tokens when the refresh is rejected, and map API failures to codes without
provider text.

- Implementation: packages/claude-local/src/index.ts
- Implementation: packages/claude-local/src/oauth.ts
- Implementation: packages/claude-local/src/storage.ts
- Implementation: packages/claude-local/src/errors.ts
- Formal: none (protocol checks covered by native tests)
- Verify: test loopback rejects a wrong state
- Verify: test an expired token refreshes with the rotated replacement; a rejected refresh requires sign-in
- Verify: test a 401 followed by a rejected refresh requires sign-in and clears the tokens
- Verify: test API failures map to codes without leaking text

#### Scenario: A wrong state on the loopback

- **WHEN** the loopback callback carries a state from another attempt
- **THEN** sign-in fails and no token is exchanged

### Requirement: Local Grok runtime spends each grant once

`@byos/grok-local` SHALL run the device flow through pending and slow-down, serialize concurrent
refreshes on a process lock so one grant is spent once, persist a rotated grant even when the caller
cancels, delete tokens on a 400/401 refresh and keep a valid token on other failures, and retry a
401 at most once.

- Implementation: packages/grok-local/src/index.ts
- Implementation: packages/grok-local/src/device.ts
- Implementation: packages/grok-local/src/storage.ts
- Implementation: packages/grok-local/src/errors.ts
- Formal: none (process-lock serialization covered by native concurrency tests)
- Verify: test concurrent callers serialize on the process lock and spend one grant
- Verify: test a rotated grant is persisted even when the caller cancels mid-refresh
- Verify: test refresh 400/401 deletes the tokens and reconnects; other failures keep a valid token
- Verify: test run retries once on a 401 with a forced refresh, never on other statuses or twice

#### Scenario: Two processes refresh together

- **WHEN** two callers find the token near expiry at once
- **THEN** the refresh grant is sent once and both use the rotated token

### Requirement: Local Gemini runtime hands images only the access token

`@byos/gemini-local` SHALL sign in with a pasted code and refuse a wrong code with fixed text, give an
image run only the access token (refreshing a near-expired sign-in first), return only real images,
and map failures to fixed reasons.

- Implementation: packages/gemini-local/src/index.ts
- Implementation: packages/gemini-local/src/storage.ts
- Implementation: packages/gemini-local/src/errors.ts
- Formal: none (covered by native tests)
- Verify: test a wrong code is refused with fixed text
- Verify: test an image run gets only the access token, refreshes a near-expired sign-in first, and returns only real images
- Verify: test sign-in documents: a stand-in carries no refresh or identity token; images are sniffed

#### Scenario: A failed image run

- **WHEN** the image helper fails
- **THEN** the caller gets a fixed reason, not the helper's output

### Requirement: On-device MLX runs only on Apple silicon through its helper

`@byos/mlx-local` SHALL offer nothing and spawn nothing off Apple silicon, report a missing helper
instead of throwing, keep bad model ids from reaching the helper, cancel generation when the caller
aborts or stops reading, restart a crashed helper on the next call, and shape streamed text into
answer and reasoning without emitting anything it must take back.

- Implementation: packages/mlx-local/src/index.ts
- Implementation: packages/mlx-local/src/shape.ts
- Implementation: packages/mlx-local/scripts/build-bridge.sh
- Implementation: packages/mlx-local/scripts/smoke.mjs
- Implementation: packages/mlx-local/swift/Sources/ByosMLX/Engine.swift
- Implementation: packages/mlx-local/swift/Sources/ByosMLX/Hub.swift
- Implementation: packages/mlx-local/swift/Sources/ByosMLX/Policy.swift
- Implementation: packages/mlx-local/swift/Sources/byos-mlx/main.swift
- Formal: none (helper protocol covered by native tests against a fake helper; Metal generation is smoke-tested on a real Mac)
- Verify: test off Apple silicon nothing is offered and nothing is spawned
- Verify: test download reports clamped progress; bad ids never reach the helper
- Verify: test aborting a generation cancels it in the helper
- Verify: test a crashed helper fails the request and restarts on the next call
- Verify: test nothing is emitted that must be taken back

#### Scenario: A stop string split across chunks

- **WHEN** a stop string arrives split across two chunks
- **THEN** the answer ends at the stop string and nothing after it is emitted
