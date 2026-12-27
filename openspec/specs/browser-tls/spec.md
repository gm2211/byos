# Browser TLS Specification

## Purpose

Some provider endpoints refuse browsers. `@byos/browser-tls` runs TLS inside the page (a pinned
rustls engine compiled to WebAssembly) and sends only ciphertext through the host's relay, so the
host never sees a token or a prompt.

## Requirements

### Requirement: The relay carries only ciphertext to reviewed destinations

Each relay destination (`auth`, `responses`, `xai-auth`, `claude-auth`, `claude-api`, `grok-api`)
SHALL accept only its reviewed host, paths and headers and SHALL reject every other request shape
before any network use. Request plaintext SHALL be written only after the TLS handshake is verified.
The site session ticket request SHALL stay same-origin and SHALL NOT carry provider credentials. A
relay failure SHALL use generic copy and never include the relay's response body. There is no
plaintext fallback.

- Implementation: packages/browser-tls/src/transport.ts
- Implementation: packages/browser-tls/src/http-stream.ts
- Implementation: packages/browser-tls/src/index.ts
- Implementation: packages/browser-tls/rust/src/lib.rs
- Implementation: packages/browser-tls/engine/motive_browser_tls.js
- Implementation: packages/browser-tls/engine/motive_browser_tls.d.ts
- Implementation: packages/browser-tls/engine/motive_browser_tls_bg.wasm.d.ts
- Formal: none (protocol allowlists are exercised end to end through the engine by native tests)
- Verify: test request plaintext follows the verified TLS signal; abort closes the stream and frees TLS state
- Verify: test cookie session ticket request stays same-origin and does not forward provider credentials
- Verify: test relay 503 uses generic configurable copy and never includes its response body
- Verify: test xai refresh route validates; every other auth.x.ai shape is rejected before any network use
- Verify: test claude token route validates; every other platform.claude.com shape is rejected before any network use
- Verify: test claude-api allows only Messages and the model list on api.anthropic.com
- Verify: test grok-api allows only Responses, chat completions and the model list on the Grok CLI endpoint

#### Scenario: An unreviewed path

- **WHEN** a caller asks the `claude-api` destination for a path other than Messages or the model list
- **THEN** the request is rejected before the relay is dialed

### Requirement: The engine build is reproducible and pinned

The shipped WebAssembly engine SHALL match the reviewed build manifest: the hashes of the Rust
sources, lockfile and build script, and the engine outputs. `npm run check` SHALL fail when they
drift. The engine's production code SHALL NOT panic on input (no `unwrap`, `expect` or `panic!`
outside tests, apart from the one reviewed infallible TLS 1.3 configuration call).

- Implementation: packages/browser-tls/scripts/build-engine.sh
- Implementation: packages/browser-tls/scripts/verify-engine.mjs
- Implementation: scripts/verify-engine.mjs
- Implementation: lint/rust-panic-rule.mjs
- Formal: none (build provenance is a hash comparison; panics are a Clippy rule run in CI)
- Verify: test engine manifest matches the reviewed sources and outputs, and a tampered engine fails

#### Scenario: A source edit without a rebuild

- **WHEN** `rust/src/lib.rs` changes but the engine is not rebuilt
- **THEN** `npm run check` fails on the manifest hash
