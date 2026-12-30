## MODIFIED Requirements

### Requirement: Command palette stays provider-free

No source in `packages/commands/src` SHALL import `@byos/core` or any other `@byos/*` provider
package. An ESLint `no-restricted-imports` rule and the AEL forbids in `.ael/system.k` enforce this.

- Invariant: yes
- Implementation: eslint.config.mjs
- Test-source: lint/project-rules.test.mjs
- Formal: ael .ael
- Verify: test project rule: command palette stays provider-free

#### Scenario: The palette imports core

- **WHEN** a palette source adds `import '@byos/core'`
- **THEN** ESLint fails naming this requirement and AEL reports `arch/forbidden-dep`
