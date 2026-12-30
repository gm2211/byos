# Architecture Specification

## Purpose

The kit ships browser packages, Node-local runtimes and a small server package. Package boundaries
keep Node-only code out of browser bundles and keep `@byos/core` the dependency-free base.

## Requirements

### Requirement: Browser packages never import Node built-ins

No production source in `@byos/core`, `@byos/commands`, `@byos/providers`, `@byos/browser-tls`,
`@byos/codex` or `@byos/react` SHALL import a Node built-in module (`node:*`, `fs`, `http`, `crypto`
and the like). Build scripts beside a package (`packages/commands/*.mjs`, `packages/browser-tls/scripts/`)
run in Node and are outside this rule. An ESLint `no-restricted-imports` rule and the AEL forbid on
`node_builtins` in `.ael/system.k` enforce this.

- Invariant: yes
- Formal: ael .ael
- Implementation: eslint.config.mjs
- Implementation: .ael/system.k
- Test-source: lint/project-rules.test.mjs
- Verify: test project rule: browser packages never import Node built-ins

#### Scenario: A browser package imports fs

- **WHEN** a production file in `@byos/core` adds `import { readFileSync } from 'node:fs'`
- **THEN** ESLint fails with a message naming this requirement

### Requirement: Package boundaries follow the dependency direction

`@byos/core` SHALL depend on no other kit package. Browser packages SHALL NOT depend on
`@byos/server` or on any Node-local runtime. `@byos/server` SHALL NOT depend on the UI or browser
adapter packages, and the local runtimes SHALL NOT depend on the UI packages or the server. The AEL
model in `.ael/system.k` declares these forbids and its negative control injects a forbidden import.

- Invariant: yes
- Implementation: .ael/system.k
- Test-source: lint/boundaries.test.mjs
- Formal: ael .ael
- Verify: test boundary check: package imports follow the AEL forbids, including type-only imports

#### Scenario: Core imports a provider package

- **WHEN** a core source imports `@byos/providers`
- **THEN** AEL reports `arch/forbidden-dep`
