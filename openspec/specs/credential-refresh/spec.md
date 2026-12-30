# Credential Refresh Specification

## Purpose

Providers that rotate the refresh grant (Codex, Claude, Grok) sign the person out when the same grant
is spent twice or when a refresh overwrites a newer sign-in. This capability keeps refreshes
single-flight and never lets a refresh replace a credential that changed while it ran.

## Requirements

### Requirement: Single-flight credential refresh

`createCredentialRefresher` SHALL run at most one refresh per lock name at a time, across callers in
the page and, when Web Locks exist, across tabs. Before sending the grant and again after the
provider answers, it SHALL re-read the vault. If the stored credential changed, it SHALL return the
newer credential (or ask to reconnect when it was removed) and SHALL NOT send the old grant or save
the response. A caller that aborts SHALL stop waiting without cancelling the shared refresh.

- Invariant: yes
- Implementation: packages/core/src/refresh-lock.ts
- Caller: packages/codex/src/provider.ts
- Caller: packages/codex/src/plan.ts
- Caller: packages/providers/src/claude.ts
- Caller: packages/providers/src/grok-sign-in.ts
- Formal: quint formal/models/CredentialRefresh.qnt noStaleOverwrite main=CredentialRefresh
- Formal: quint formal/models/CredentialRefresh.qnt noStaleOverwrite main=Before expect=fails
- Formal: quint formal/models/CredentialRefresh.qnt singleSpend main=CredentialRefresh
- Formal: quint formal/models/CredentialRefresh.qnt singleSpend main=Before expect=fails
- Formal: quint formal/models/CredentialRefresh.qnt noOldGrantAfterChange main=CredentialRefresh
- Formal: quint formal/models/CredentialRefresh.qnt noOldGrantAfterChange main=Before expect=fails
- Formal: quint formal/models/CredentialRefresh.qnt singleSpend main=NoLock expect=fails
- Formal: quint formal/models/CredentialRefresh.qnt noOldGrantAfterChange main=NoRecheckBefore expect=fails
- Formal: quint formal/models/CredentialRefresh.qnt noStaleOverwrite main=NoRecheckAfter expect=fails
- Verify: test createCredentialRefresher runs one refresh for parallel callers and never overwrites a newer credential
- Verify: test trace replay: CredentialRefresh model traces match createCredentialRefresher
- Verify: test refresh never overwrites a credential changed while request is in flight
- Verify: test one canceled inference stops waiting without aborting a shared credential refresh
- Verify: test parallel streams share one refresh with navigator.locks

#### Scenario: Two tabs refresh at once

- **WHEN** two callers holding the same expiring token ask for a refresh together
- **THEN** the provider receives the refresh grant once and both callers get the rotated credential

#### Scenario: The person reconnects during a refresh

- **WHEN** the vault is set to another account's credential while a refresh is waiting for the provider
- **THEN** the refresh response is discarded and the new account's credential is returned, not overwritten
