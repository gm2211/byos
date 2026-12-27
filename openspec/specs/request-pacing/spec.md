# Request Pacing Specification

## Purpose

The person's own AI requests come before background work, and a burst of background work must not
fill a provider's rate limit. Rate limits and overloads turn into short retries, cooldowns and plain
sentences instead of raw provider errors. TypeScript and Swift share the same policy vectors.

## Requirements

### Requirement: Foreground requests come first

`RequestPacer` SHALL start a foreground request immediately. It SHALL NOT start a background request
while any foreground request is in flight. A background request of width `w` SHALL start only while
fewer than `w` background requests are in flight, so default (width 1) background work runs one at a
time. Waiting background requests SHALL start in arrival order, and finishing the last foreground
request SHALL resume them. A request that throws SHALL still release its slot.

Known limit: a wider background request may start next to a width-1 request already running; the
model records this as `backgroundWithinEveryWidth` failing.

- Implementation: packages/core/src/request-pacer.ts
- Implementation: packages/core/swift/Sources/ByosCore/RequestPacer.swift
- Formal: quint formal/models/RequestPacer.qnt noBackgroundStartDuringForeground main=RequestPacer
- Formal: quint formal/models/RequestPacer.qnt noBackgroundStartDuringForeground main=Before expect=fails
- Formal: quint formal/models/RequestPacer.qnt backgroundWithinWidth main=RequestPacer
- Formal: quint formal/models/RequestPacer.qnt backgroundWithinWidth main=NoWidthGate expect=fails
- Formal: quint formal/models/RequestPacer.qnt fifoBackground main=RequestPacer
- Formal: quint formal/models/RequestPacer.qnt fifoBackground main=LifoQueue expect=fails
- Formal: quint formal/models/RequestPacer.qnt oneNarrowAtATime main=RequestPacer
- Formal: quint formal/models/RequestPacer.qnt oneNarrowAtATime main=NoWidthGate expect=fails
- Formal: quint formal/models/RequestPacer.qnt noStrandedWaiter main=RequestPacer
- Formal: quint formal/models/RequestPacer.qnt noStrandedWaiter main=NoResumeOnForegroundFinish expect=fails
- Verify: test pacer holds background work while a foreground request runs
- Verify: test pacer runs background work one at a time by default, in order
- Verify: test pacer lets wider work run several at once
- Verify: test foreground never waits, and run releases its slot on failure
- Verify: test trace replay: RequestPacer model traces match the production pacer
- Verify: test testBackgroundWaitsWhileForegroundRuns
- Verify: test testBackgroundRunsOneAtATimeByDefault

#### Scenario: The person asks while background work queues

- **WHEN** a foreground request is in flight and two background requests arrive
- **THEN** neither background request starts until the foreground request finishes, and then they start one at a time in arrival order

### Requirement: Busy providers cool down with plain messages

`decideBusy` and `BusyCooldowns` SHALL retry a rate limit or overload with the shared backoffs,
honor a longer `retry-after`, fail at once and cool down when the wait exceeds the limit, never retry
background work, and keep a shorter cooldown from cutting a longer one short. Messages SHALL come
from the shared vectors and SHALL NOT include the provider's raw response body.

- Implementation: packages/core/src/provider-busy.ts
- Implementation: packages/core/swift/Sources/ByosCore/ProviderBusy.swift
- Formal: none (finite decision table checked against the shared conformance vectors in both languages)
- Verify: test the busy policy matches the vectors
- Verify: test providerErrorMessage matches every vector and never returns the raw body
- Verify: test background requests are never retried and stop during any cooldown
- Verify: test cooldowns end, and a shorter one never cuts a longer one short
- Verify: test testDecisionsMatchTheVectors
- Verify: test testCooldownsEndAndAreNeverCutShort

#### Scenario: A lasting rate limit

- **WHEN** a provider keeps answering 429 past the retries
- **THEN** the caller gets a plain sentence without provider boilerplate and the next request is stopped by the cooldown
