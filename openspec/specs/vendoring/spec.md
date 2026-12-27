# Vendoring and Examples Specification

## Purpose

Consumers take the kit as a pinned commit through `scripts/vendor.mjs` and must not patch vendored
source. The examples show how a consumer binds the kit, including the local ChatGPT bridge.

## Requirements

### Requirement: Vendoring exports a pinned commit reproducibly

`scripts/vendor.mjs` SHALL export only tracked files of the pinned revision (never ignored or dirty
worktree files), include transitive workspace dependencies, remove stale generated packages while
keeping unrelated consumer files, refuse to let a Node-only package replace a browser bundle, reject
output paths aliased into the source, and produce byte-identical bundles for the same pin.

- Implementation: scripts/vendor.mjs
- Formal: none (file-system effects covered by native tests in temporary repositories)
- Verify: test ignored and dirty worktree files never enter the pinned source export
- Verify: test SHA-pinned package vendoring includes transitive dependencies and rewrites local paths
- Verify: test Node-only packages vendor normally but cannot replace a browser bundle
- Verify: test independent pinned exports produce byte-identical bundles without temporary paths
- Verify: test canonical path checks reject output or revision paths aliased into source

#### Scenario: A dirty worktree

- **WHEN** the source checkout has an uncommitted edit
- **THEN** the vendored export contains the pinned revision's file, not the edit

### Requirement: The local ChatGPT example bridge returns only safe output

The example server SHALL protect mutating routes, return only completed safe output, and never
forward unexpected client error text, while keeping actionable usage-limit errors. The React example
SHALL typecheck against the published packages.

- Implementation: examples/chatgpt-local/server.mjs
- Implementation: examples/react/main.tsx
- Formal: none (covered by native tests and a strict typecheck)
- Verify: test local UI bridge protects mutations and only returns completed safe output
- Verify: test bridge does not expose unexpected client error text
- Verify: test bridge preserves actionable usage-limit errors without forwarding raw messages

#### Scenario: A cross-site mutation

- **WHEN** a request without the bridge's protection tries a mutating route
- **THEN** it is refused
