// Bounded model of `createCredentialRefresher` (packages/core/src/refresh-lock.ts), used by the Codex
// device-code adapter (packages/codex/src/provider.ts), the ChatGPT plan adapter
// (packages/codex/src/plan.ts), Claude plan sign-ins (packages/providers/src/claude.ts) and Grok
// sign-ins (packages/providers/src/grok-sign-in.ts). Those providers rotate the refresh grant: once a
// grant is sent, the provider treats it as spent, and a second send signs the driver out.
//
// State and action mapping to the production code:
//   vault         the credential the site's vault holds: `options.readCredential()` /
//                 `options.saveCredential(value)`. 0 means cleared (`readCredential()` is falsy).
//                 Credentials are opaque strings in production; here each new one gets a fresh id
//                 (`nextId`), because two distinct sign-ins or refreshes never produce the same string.
//   callers       one entry per caller of `refreshed(token, refresh)`, typically one per tab. `start`
//                 is the `token` argument: the credential this refresh started from (current or stale).
//   lock          the exclusive Web Lock
//                 `navigator.locks.request(lockName, { mode: 'exclusive' }, run)`. The per-page
//                 `inflight` promise only joins callers of the same page onto one `run`, so the
//                 cross-tab lock is what serializes `run`; it is modeled directly.
//   sent          how many times each grant reached the provider (the `refresh()` call).
//   begin(c, t)   a caller enters `refreshed(t, ...)` and queues for the lock; t is the current
//                 credential or a stale one a request already in flight was holding.
//   acquire(c)    any queued caller may get the free lock (browsers grant Web Locks in request
//                 order, a subset of these interleavings). `run` starts under the lock:
//                 `latest = readCredential()`; if `latest !== token` it returns `latest` or throws
//                 `reconnectError()` without refreshing; otherwise it calls `refresh()`, which sends
//                 the grant synchronously before its first await. That check and the send happen in
//                 one JavaScript task, so they are one atomic step here.
//   respond(c)    `refresh()` resolves with the rotated credential; `afterRefresh = readCredential()`;
//                 if it changed, return it or throw `reconnectError()`, else `saveCredential(next)`.
//                 Read and save are synchronous in one task, so this is one atomic step. The lock is
//                 released when `run` settles.
//   refreshFails(c) `refresh()` rejects before the grant reached the provider (offline, DNS); nothing
//                 is saved and the grant is still unspent, so that send is not counted.
//   reconnect     the user signs in again: the vault gets a new account's credential.
//   disconnect    the user signs out: the vault is cleared.
//
// Out of scope: a provider that consumes a grant and whose response is then lost (the next refresh
// has to resend the same grant; no client design avoids that), and browsers without Web Locks, where
// only callers in the same page are serialized (documented in refresh-lock.ts).
//
// Modules: `CredentialRefresh` mirrors production (lock, re-read before, re-read after). `Before` is
// the naive design: no lock, no re-reads, save whatever came back. `NoLock`, `NoRecheckBefore` and
// `NoRecheckAfter` each drop one guard, to show that every guard is needed for some property.

// Production: exclusive lock, re-read before refreshing, re-read before saving.
module CredentialRefresh {
  pure val USE_LOCK = true
  pure val RECHECK_BEFORE = true
  pure val RECHECK_AFTER = true

  pure val CALLERS = Set(1, 2, 3)
  pure val MAX_ID = 5
  pure val IDS = 1.to(MAX_ID)
  pure val NONE = 0

  type Caller = { pc: str, start: int }

  var vault: int
  var nextId: int
  var lock: int
  var callers: int -> Caller
  var sent: int -> int
  // Ghost: the most recent send to the provider, with what the vault held at that moment.
  var lastSend: { happened: bool, grant: int, stored: int }
  // Ghost: the most recent save by a refresh, with what the vault held just before it.
  var lastSave: { happened: bool, start: int, replaced: int }

  action init = all {
    vault' = 1,
    nextId' = 2,
    lock' = NONE,
    callers' = CALLERS.mapBy(c => { pc: "idle", start: NONE }),
    sent' = IDS.mapBy(g => 0),
    lastSend' = { happened: false, grant: NONE, stored: NONE },
    lastSave' = { happened: false, start: NONE, replaced: NONE },
  }

  // A caller asks for a refreshed credential, starting from any credential it has seen (the current
  // one, or a stale one held by a request that was already in flight).
  action begin(c: int, t: int): bool = all {
    callers.get(c).pc == "idle",
    t >= 1, t < nextId,
    callers' = callers.set(c, { pc: "queued", start: t }),
    vault' = vault, nextId' = nextId, lock' = lock, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action acquire(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "queued",
      not(USE_LOCK) or lock == NONE,
      if (RECHECK_BEFORE and vault != me.start) all {
        // `latest !== token`: hand back the newer credential (or the reconnect error); no refresh.
        callers' = callers.set(c, { pc: "idle", start: NONE }),
        lock' = lock, sent' = sent, lastSend' = lastSend,
      } else all {
        // `refresh()` sends `me.start`'s grant to the provider.
        callers' = callers.set(c, { ...me, pc: "refreshing" }),
        lock' = if (USE_LOCK) c else lock,
        sent' = sent.set(me.start, sent.get(me.start) + 1),
        lastSend' = { happened: true, grant: me.start, stored: vault },
      },
      vault' = vault, nextId' = nextId, lastSave' = lastSave,
    }
  }

  action respond(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      nextId <= MAX_ID,
      nextId' = nextId + 1,
      if (RECHECK_AFTER and vault != me.start) all {
        // `afterRefresh !== token`: keep the user's newer choice.
        vault' = vault, lastSave' = lastSave,
      } else all {
        vault' = nextId,
        lastSave' = { happened: true, start: me.start, replaced: vault },
      },
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent, lastSend' = lastSend,
    }
  }

  action refreshFails(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent.set(me.start, sent.get(me.start) - 1),
      vault' = vault, nextId' = nextId, lastSend' = lastSend, lastSave' = lastSave,
    }
  }

  action reconnect: bool = all {
    nextId <= MAX_ID,
    vault' = nextId,
    nextId' = nextId + 1,
    lock' = lock, callers' = callers, sent' = sent, lastSend' = lastSend, lastSave' = lastSave,
  }

  action disconnect: bool = all {
    vault != NONE,
    vault' = NONE,
    nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action stutter: bool = all {
    vault' = vault, nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action step = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      reconnect,
      disconnect,
      stutter,
    }
  }

  // Trace generation only (`quint run --step=simStep`): the same transitions as `step`, with the
  // user's reconnect and disconnect drawn less often so sampled traces reach the refresh itself.
  action simStep = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    nondet userActs = 1.to(6).oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      all { userActs == 1, reconnect },
      all { userActs == 1, disconnect },
    }
  }

  // A refresh saves only over the credential it started from, so a credential the user set by
  // reconnecting (or cleared by disconnecting), or one another tab saved, is never replaced by the
  // rotated credential of a refresh that started from an older token.
  val noStaleOverwrite = not(lastSave.happened) or lastSave.replaced == lastSave.start

  // Each rotating grant reaches the provider at most once.
  val singleSpend = IDS.forall(g => sent.get(g) <= 1)

  // A grant is sent only while the vault still holds it: never the old account's grant after a
  // reconnect, a disconnect, or another tab's refresh changed the stored credential.
  val noOldGrantAfterChange = not(lastSend.happened) or lastSend.grant == lastSend.stored
}

// Naive design: no lock, refresh from the caller's token, save whatever came back.
module Before {
  pure val USE_LOCK = false
  pure val RECHECK_BEFORE = false
  pure val RECHECK_AFTER = false

  pure val CALLERS = Set(1, 2, 3)
  pure val MAX_ID = 5
  pure val IDS = 1.to(MAX_ID)
  pure val NONE = 0

  type Caller = { pc: str, start: int }

  var vault: int
  var nextId: int
  var lock: int
  var callers: int -> Caller
  var sent: int -> int
  // Ghost: the most recent send to the provider, with what the vault held at that moment.
  var lastSend: { happened: bool, grant: int, stored: int }
  // Ghost: the most recent save by a refresh, with what the vault held just before it.
  var lastSave: { happened: bool, start: int, replaced: int }

  action init = all {
    vault' = 1,
    nextId' = 2,
    lock' = NONE,
    callers' = CALLERS.mapBy(c => { pc: "idle", start: NONE }),
    sent' = IDS.mapBy(g => 0),
    lastSend' = { happened: false, grant: NONE, stored: NONE },
    lastSave' = { happened: false, start: NONE, replaced: NONE },
  }

  // A caller asks for a refreshed credential, starting from any credential it has seen (the current
  // one, or a stale one held by a request that was already in flight).
  action begin(c: int, t: int): bool = all {
    callers.get(c).pc == "idle",
    t >= 1, t < nextId,
    callers' = callers.set(c, { pc: "queued", start: t }),
    vault' = vault, nextId' = nextId, lock' = lock, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action acquire(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "queued",
      not(USE_LOCK) or lock == NONE,
      if (RECHECK_BEFORE and vault != me.start) all {
        // `latest !== token`: hand back the newer credential (or the reconnect error); no refresh.
        callers' = callers.set(c, { pc: "idle", start: NONE }),
        lock' = lock, sent' = sent, lastSend' = lastSend,
      } else all {
        // `refresh()` sends `me.start`'s grant to the provider.
        callers' = callers.set(c, { ...me, pc: "refreshing" }),
        lock' = if (USE_LOCK) c else lock,
        sent' = sent.set(me.start, sent.get(me.start) + 1),
        lastSend' = { happened: true, grant: me.start, stored: vault },
      },
      vault' = vault, nextId' = nextId, lastSave' = lastSave,
    }
  }

  action respond(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      nextId <= MAX_ID,
      nextId' = nextId + 1,
      if (RECHECK_AFTER and vault != me.start) all {
        // `afterRefresh !== token`: keep the user's newer choice.
        vault' = vault, lastSave' = lastSave,
      } else all {
        vault' = nextId,
        lastSave' = { happened: true, start: me.start, replaced: vault },
      },
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent, lastSend' = lastSend,
    }
  }

  action refreshFails(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent.set(me.start, sent.get(me.start) - 1),
      vault' = vault, nextId' = nextId, lastSend' = lastSend, lastSave' = lastSave,
    }
  }

  action reconnect: bool = all {
    nextId <= MAX_ID,
    vault' = nextId,
    nextId' = nextId + 1,
    lock' = lock, callers' = callers, sent' = sent, lastSend' = lastSend, lastSave' = lastSave,
  }

  action disconnect: bool = all {
    vault != NONE,
    vault' = NONE,
    nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action stutter: bool = all {
    vault' = vault, nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action step = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      reconnect,
      disconnect,
      stutter,
    }
  }

  // Trace generation only (`quint run --step=simStep`): the same transitions as `step`, with the
  // user's reconnect and disconnect drawn less often so sampled traces reach the refresh itself.
  action simStep = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    nondet userActs = 1.to(6).oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      all { userActs == 1, reconnect },
      all { userActs == 1, disconnect },
    }
  }

  // A refresh saves only over the credential it started from, so a credential the user set by
  // reconnecting (or cleared by disconnecting), or one another tab saved, is never replaced by the
  // rotated credential of a refresh that started from an older token.
  val noStaleOverwrite = not(lastSave.happened) or lastSave.replaced == lastSave.start

  // Each rotating grant reaches the provider at most once.
  val singleSpend = IDS.forall(g => sent.get(g) <= 1)

  // A grant is sent only while the vault still holds it: never the old account's grant after a
  // reconnect, a disconnect, or another tab's refresh changed the stored credential.
  val noOldGrantAfterChange = not(lastSend.happened) or lastSend.grant == lastSend.stored
}

// Mutation: both re-reads but no lock (two tabs can both pass the first re-read).
module NoLock {
  pure val USE_LOCK = false
  pure val RECHECK_BEFORE = true
  pure val RECHECK_AFTER = true

  pure val CALLERS = Set(1, 2, 3)
  pure val MAX_ID = 5
  pure val IDS = 1.to(MAX_ID)
  pure val NONE = 0

  type Caller = { pc: str, start: int }

  var vault: int
  var nextId: int
  var lock: int
  var callers: int -> Caller
  var sent: int -> int
  // Ghost: the most recent send to the provider, with what the vault held at that moment.
  var lastSend: { happened: bool, grant: int, stored: int }
  // Ghost: the most recent save by a refresh, with what the vault held just before it.
  var lastSave: { happened: bool, start: int, replaced: int }

  action init = all {
    vault' = 1,
    nextId' = 2,
    lock' = NONE,
    callers' = CALLERS.mapBy(c => { pc: "idle", start: NONE }),
    sent' = IDS.mapBy(g => 0),
    lastSend' = { happened: false, grant: NONE, stored: NONE },
    lastSave' = { happened: false, start: NONE, replaced: NONE },
  }

  // A caller asks for a refreshed credential, starting from any credential it has seen (the current
  // one, or a stale one held by a request that was already in flight).
  action begin(c: int, t: int): bool = all {
    callers.get(c).pc == "idle",
    t >= 1, t < nextId,
    callers' = callers.set(c, { pc: "queued", start: t }),
    vault' = vault, nextId' = nextId, lock' = lock, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action acquire(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "queued",
      not(USE_LOCK) or lock == NONE,
      if (RECHECK_BEFORE and vault != me.start) all {
        // `latest !== token`: hand back the newer credential (or the reconnect error); no refresh.
        callers' = callers.set(c, { pc: "idle", start: NONE }),
        lock' = lock, sent' = sent, lastSend' = lastSend,
      } else all {
        // `refresh()` sends `me.start`'s grant to the provider.
        callers' = callers.set(c, { ...me, pc: "refreshing" }),
        lock' = if (USE_LOCK) c else lock,
        sent' = sent.set(me.start, sent.get(me.start) + 1),
        lastSend' = { happened: true, grant: me.start, stored: vault },
      },
      vault' = vault, nextId' = nextId, lastSave' = lastSave,
    }
  }

  action respond(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      nextId <= MAX_ID,
      nextId' = nextId + 1,
      if (RECHECK_AFTER and vault != me.start) all {
        // `afterRefresh !== token`: keep the user's newer choice.
        vault' = vault, lastSave' = lastSave,
      } else all {
        vault' = nextId,
        lastSave' = { happened: true, start: me.start, replaced: vault },
      },
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent, lastSend' = lastSend,
    }
  }

  action refreshFails(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent.set(me.start, sent.get(me.start) - 1),
      vault' = vault, nextId' = nextId, lastSend' = lastSend, lastSave' = lastSave,
    }
  }

  action reconnect: bool = all {
    nextId <= MAX_ID,
    vault' = nextId,
    nextId' = nextId + 1,
    lock' = lock, callers' = callers, sent' = sent, lastSend' = lastSend, lastSave' = lastSave,
  }

  action disconnect: bool = all {
    vault != NONE,
    vault' = NONE,
    nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action stutter: bool = all {
    vault' = vault, nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action step = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      reconnect,
      disconnect,
      stutter,
    }
  }

  // Trace generation only (`quint run --step=simStep`): the same transitions as `step`, with the
  // user's reconnect and disconnect drawn less often so sampled traces reach the refresh itself.
  action simStep = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    nondet userActs = 1.to(6).oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      all { userActs == 1, reconnect },
      all { userActs == 1, disconnect },
    }
  }

  // A refresh saves only over the credential it started from, so a credential the user set by
  // reconnecting (or cleared by disconnecting), or one another tab saved, is never replaced by the
  // rotated credential of a refresh that started from an older token.
  val noStaleOverwrite = not(lastSave.happened) or lastSave.replaced == lastSave.start

  // Each rotating grant reaches the provider at most once.
  val singleSpend = IDS.forall(g => sent.get(g) <= 1)

  // A grant is sent only while the vault still holds it: never the old account's grant after a
  // reconnect, a disconnect, or another tab's refresh changed the stored credential.
  val noOldGrantAfterChange = not(lastSend.happened) or lastSend.grant == lastSend.stored
}

// Mutation: lock and re-read after, but refresh from the caller's token without re-reading.
module NoRecheckBefore {
  pure val USE_LOCK = true
  pure val RECHECK_BEFORE = false
  pure val RECHECK_AFTER = true

  pure val CALLERS = Set(1, 2, 3)
  pure val MAX_ID = 5
  pure val IDS = 1.to(MAX_ID)
  pure val NONE = 0

  type Caller = { pc: str, start: int }

  var vault: int
  var nextId: int
  var lock: int
  var callers: int -> Caller
  var sent: int -> int
  // Ghost: the most recent send to the provider, with what the vault held at that moment.
  var lastSend: { happened: bool, grant: int, stored: int }
  // Ghost: the most recent save by a refresh, with what the vault held just before it.
  var lastSave: { happened: bool, start: int, replaced: int }

  action init = all {
    vault' = 1,
    nextId' = 2,
    lock' = NONE,
    callers' = CALLERS.mapBy(c => { pc: "idle", start: NONE }),
    sent' = IDS.mapBy(g => 0),
    lastSend' = { happened: false, grant: NONE, stored: NONE },
    lastSave' = { happened: false, start: NONE, replaced: NONE },
  }

  // A caller asks for a refreshed credential, starting from any credential it has seen (the current
  // one, or a stale one held by a request that was already in flight).
  action begin(c: int, t: int): bool = all {
    callers.get(c).pc == "idle",
    t >= 1, t < nextId,
    callers' = callers.set(c, { pc: "queued", start: t }),
    vault' = vault, nextId' = nextId, lock' = lock, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action acquire(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "queued",
      not(USE_LOCK) or lock == NONE,
      if (RECHECK_BEFORE and vault != me.start) all {
        // `latest !== token`: hand back the newer credential (or the reconnect error); no refresh.
        callers' = callers.set(c, { pc: "idle", start: NONE }),
        lock' = lock, sent' = sent, lastSend' = lastSend,
      } else all {
        // `refresh()` sends `me.start`'s grant to the provider.
        callers' = callers.set(c, { ...me, pc: "refreshing" }),
        lock' = if (USE_LOCK) c else lock,
        sent' = sent.set(me.start, sent.get(me.start) + 1),
        lastSend' = { happened: true, grant: me.start, stored: vault },
      },
      vault' = vault, nextId' = nextId, lastSave' = lastSave,
    }
  }

  action respond(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      nextId <= MAX_ID,
      nextId' = nextId + 1,
      if (RECHECK_AFTER and vault != me.start) all {
        // `afterRefresh !== token`: keep the user's newer choice.
        vault' = vault, lastSave' = lastSave,
      } else all {
        vault' = nextId,
        lastSave' = { happened: true, start: me.start, replaced: vault },
      },
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent, lastSend' = lastSend,
    }
  }

  action refreshFails(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent.set(me.start, sent.get(me.start) - 1),
      vault' = vault, nextId' = nextId, lastSend' = lastSend, lastSave' = lastSave,
    }
  }

  action reconnect: bool = all {
    nextId <= MAX_ID,
    vault' = nextId,
    nextId' = nextId + 1,
    lock' = lock, callers' = callers, sent' = sent, lastSend' = lastSend, lastSave' = lastSave,
  }

  action disconnect: bool = all {
    vault != NONE,
    vault' = NONE,
    nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action stutter: bool = all {
    vault' = vault, nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action step = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      reconnect,
      disconnect,
      stutter,
    }
  }

  // Trace generation only (`quint run --step=simStep`): the same transitions as `step`, with the
  // user's reconnect and disconnect drawn less often so sampled traces reach the refresh itself.
  action simStep = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    nondet userActs = 1.to(6).oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      all { userActs == 1, reconnect },
      all { userActs == 1, disconnect },
    }
  }

  // A refresh saves only over the credential it started from, so a credential the user set by
  // reconnecting (or cleared by disconnecting), or one another tab saved, is never replaced by the
  // rotated credential of a refresh that started from an older token.
  val noStaleOverwrite = not(lastSave.happened) or lastSave.replaced == lastSave.start

  // Each rotating grant reaches the provider at most once.
  val singleSpend = IDS.forall(g => sent.get(g) <= 1)

  // A grant is sent only while the vault still holds it: never the old account's grant after a
  // reconnect, a disconnect, or another tab's refresh changed the stored credential.
  val noOldGrantAfterChange = not(lastSend.happened) or lastSend.grant == lastSend.stored
}

// Mutation: lock and re-read before, but save the rotated credential unconditionally.
module NoRecheckAfter {
  pure val USE_LOCK = true
  pure val RECHECK_BEFORE = true
  pure val RECHECK_AFTER = false

  pure val CALLERS = Set(1, 2, 3)
  pure val MAX_ID = 5
  pure val IDS = 1.to(MAX_ID)
  pure val NONE = 0

  type Caller = { pc: str, start: int }

  var vault: int
  var nextId: int
  var lock: int
  var callers: int -> Caller
  var sent: int -> int
  // Ghost: the most recent send to the provider, with what the vault held at that moment.
  var lastSend: { happened: bool, grant: int, stored: int }
  // Ghost: the most recent save by a refresh, with what the vault held just before it.
  var lastSave: { happened: bool, start: int, replaced: int }

  action init = all {
    vault' = 1,
    nextId' = 2,
    lock' = NONE,
    callers' = CALLERS.mapBy(c => { pc: "idle", start: NONE }),
    sent' = IDS.mapBy(g => 0),
    lastSend' = { happened: false, grant: NONE, stored: NONE },
    lastSave' = { happened: false, start: NONE, replaced: NONE },
  }

  // A caller asks for a refreshed credential, starting from any credential it has seen (the current
  // one, or a stale one held by a request that was already in flight).
  action begin(c: int, t: int): bool = all {
    callers.get(c).pc == "idle",
    t >= 1, t < nextId,
    callers' = callers.set(c, { pc: "queued", start: t }),
    vault' = vault, nextId' = nextId, lock' = lock, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action acquire(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "queued",
      not(USE_LOCK) or lock == NONE,
      if (RECHECK_BEFORE and vault != me.start) all {
        // `latest !== token`: hand back the newer credential (or the reconnect error); no refresh.
        callers' = callers.set(c, { pc: "idle", start: NONE }),
        lock' = lock, sent' = sent, lastSend' = lastSend,
      } else all {
        // `refresh()` sends `me.start`'s grant to the provider.
        callers' = callers.set(c, { ...me, pc: "refreshing" }),
        lock' = if (USE_LOCK) c else lock,
        sent' = sent.set(me.start, sent.get(me.start) + 1),
        lastSend' = { happened: true, grant: me.start, stored: vault },
      },
      vault' = vault, nextId' = nextId, lastSave' = lastSave,
    }
  }

  action respond(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      nextId <= MAX_ID,
      nextId' = nextId + 1,
      if (RECHECK_AFTER and vault != me.start) all {
        // `afterRefresh !== token`: keep the user's newer choice.
        vault' = vault, lastSave' = lastSave,
      } else all {
        vault' = nextId,
        lastSave' = { happened: true, start: me.start, replaced: vault },
      },
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent, lastSend' = lastSend,
    }
  }

  action refreshFails(c: int): bool = {
    val me = callers.get(c)
    all {
      me.pc == "refreshing",
      callers' = callers.set(c, { pc: "idle", start: NONE }),
      lock' = if (USE_LOCK) NONE else lock,
      sent' = sent.set(me.start, sent.get(me.start) - 1),
      vault' = vault, nextId' = nextId, lastSend' = lastSend, lastSave' = lastSave,
    }
  }

  action reconnect: bool = all {
    nextId <= MAX_ID,
    vault' = nextId,
    nextId' = nextId + 1,
    lock' = lock, callers' = callers, sent' = sent, lastSend' = lastSend, lastSave' = lastSave,
  }

  action disconnect: bool = all {
    vault != NONE,
    vault' = NONE,
    nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action stutter: bool = all {
    vault' = vault, nextId' = nextId, lock' = lock, callers' = callers, sent' = sent,
    lastSend' = lastSend, lastSave' = lastSave,
  }

  action step = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      reconnect,
      disconnect,
      stutter,
    }
  }

  // Trace generation only (`quint run --step=simStep`): the same transitions as `step`, with the
  // user's reconnect and disconnect drawn less often so sampled traces reach the refresh itself.
  action simStep = {
    nondet c = CALLERS.oneOf()
    nondet t = IDS.oneOf()
    nondet userActs = 1.to(6).oneOf()
    any {
      begin(c, vault),
      begin(c, t),
      acquire(c),
      respond(c),
      refreshFails(c),
      all { userActs == 1, reconnect },
      all { userActs == 1, disconnect },
    }
  }

  // A refresh saves only over the credential it started from, so a credential the user set by
  // reconnecting (or cleared by disconnecting), or one another tab saved, is never replaced by the
  // rotated credential of a refresh that started from an older token.
  val noStaleOverwrite = not(lastSave.happened) or lastSave.replaced == lastSave.start

  // Each rotating grant reaches the provider at most once.
  val singleSpend = IDS.forall(g => sent.get(g) <= 1)

  // A grant is sent only while the vault still holds it: never the old account's grant after a
  // reconnect, a disconnect, or another tab's refresh changed the stored credential.
  val noOldGrantAfterChange = not(lastSend.happened) or lastSend.grant == lastSend.stored
}
