# Command Palette Specification

## Purpose

`@byos/commands` is the shared command palette. It is application UI, not provider behavior, so it
carries no credentials and imports no provider package.

## Requirements

### Requirement: Command palette stays provider-free

No source in `packages/commands/src` SHALL import `@byos/core` or any other `@byos/*` provider
package. An ESLint `no-restricted-imports` rule and the AEL forbids in `.ael/system.k` enforce this.

- Implementation: eslint.config.mjs
- Test-source: lint/project-rules.test.mjs
- Formal: ael .ael
- Verify: test project rule: command palette stays provider-free

#### Scenario: The palette imports core

- **WHEN** a palette source adds `import '@byos/core'`
- **THEN** ESLint fails naming this requirement and AEL reports `arch/forbidden-dep`

### Requirement: The palette ranks, navigates and asks predictably

The palette SHALL rank matches exact > prefix > word prefix > substring > initials > typo, keep the
given order for ties and empty queries, open only on ⌘K or Ctrl+K outside IME composition, wrap
arrow keys, offer Ask first for questions, restore the question when an ask fails, abort an ask when
closed, and let async sources land after local matches without duplicates. The classic script SHALL
expose every export.

- Implementation: packages/commands/src/rank.ts
- Implementation: packages/commands/src/controller.ts
- Implementation: packages/commands/src/keys.ts
- Implementation: packages/commands/src/registry.ts
- Implementation: packages/commands/src/command.ts
- Implementation: packages/commands/src/ai.ts
- Implementation: packages/commands/src/dom.ts
- Implementation: packages/commands/src/strings.ts
- Implementation: packages/commands/src/styles.ts
- Implementation: packages/commands/src/index.ts
- Implementation: packages/commands/build-classic.mjs
- Implementation: packages/commands/build-styles.mjs
- Formal: none (ranking and key handling covered by native tests)
- Verify: test ranker tiers: exact > prefix > word prefix > substring > initials > typo; no match is -1
- Verify: test open shortcut: ⌘K or Ctrl+K only, not with Shift/Option, repeats, or IME composition
- Verify: test a failed ask restores the question with the error; closing aborts an ask in flight
- Verify: test async sources debounce, abort stale lookups, cap rows, skip duplicates, and land after local matches
- Verify: test the classic script defines ByosCommands with every export and a working controller
- Verify: test generated styles are current and every token has a fallback

#### Scenario: A typo

- **WHEN** the query has one typo
- **THEN** the intended command is still found, below exact and prefix matches
