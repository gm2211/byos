import assert from 'node:assert/strict';
import test from 'node:test';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
// Built output: the sources use NodeNext `.js` imports.
import { createCredentialRefresher } from '../dist/index.js';

// Replays ITF traces of the Quint model formal/models/CredentialRefresh.qnt (module
// `CredentialRefresh`) through `createCredentialRefresher`. Each model caller is a separate refresher
// (a tab) sharing one vault and one Web Lock name. `navigator.locks` is replaced by a lock the replay
// grants exactly when the model's `acquire(c)` step does, so the model's interleavings, including
// grant orders a FIFO browser lock would not choose, run through the production `run` callback.
// After every step the vault, the grants sent to the provider, the lock holder and each caller's
// phase must match the model state. Regenerate the committed traces with:
//   quint run --main=CredentialRefresh --step=simStep --max-samples=12 --n-traces=12 --max-steps=24 --seed=1 \
//     --out-itf='formal/models/traces/CredentialRefresh/t{seq}.itf.json' formal/models/CredentialRefresh.qnt
// Then drop `timestamp` and `description` from each file's `#meta` so the files are reproducible.
// Traces written by `specify trace export` (formal/traces/CredentialRefresh) are replayed too.

type Itf = { '#bigint': string } | string | boolean | Itf[] | { '#map': [Itf, Itf][] } | { [key: string]: Itf };
type Caller = { pc: string; start: number };
type State = { vault: number; nextId: number; lock: number; callers: Map<number, Caller>; sent: Map<number, number> };

const num = (v: Itf): number => Number((v as { '#bigint': string })['#bigint']);
const entries = (v: Itf) => (v as { '#map': [Itf, Itf][] })['#map'];

function decode(raw: Record<string, Itf>): State {
  const callers = new Map<number, Caller>();
  for (const [id, c] of entries(raw.callers)) {
    const rec = c as Record<string, Itf>;
    callers.set(num(id), { pc: rec.pc as string, start: num(rec.start) });
  }
  const sent = new Map<number, number>();
  for (const [grant, count] of entries(raw.sent)) sent.set(num(grant), num(count));
  return { vault: num(raw.vault), nextId: num(raw.nextId), lock: num(raw.lock), callers, sent };
}

const credential = (id: number) => `synthetic-credential-${id}`;
const idOf = (value: string | null) => (value === null ? 0 : Number(value.slice('synthetic-credential-'.length)));

const root = new URL('../../../', import.meta.url);
const traceFiles = ['formal/models/traces/CredentialRefresh', 'formal/traces/CredentialRefresh']
  .map(dir => new URL(`${dir}/`, root))
  .filter(dir => existsSync(dir))
  .flatMap(dir => readdirSync(dir).filter(name => name.endsWith('.itf.json')).sort().map(name => new URL(name, dir)));

const flush = () => new Promise(resolve => setImmediate(resolve));

/** A lock manager whose grants the replay controls. */
class ReplayLocks {
  holder = 0;
  readonly queued = new Map<number, () => void>();
  current = 0; // caller whose `refreshed` call is being made, so the request can be attributed
  request(_name: string, _options: unknown, callback: () => Promise<unknown>): Promise<unknown> {
    const caller = this.current;
    return new Promise((resolve, reject) => {
      this.queued.set(caller, () => {
        this.queued.delete(caller);
        this.holder = caller;
        const released = callback();
        released.then(resolve, reject).finally(() => { this.holder = 0; });
      });
    });
  }
  grant(caller: number): void {
    assert.equal(this.holder, 0, 'lock granted while held');
    const start = this.queued.get(caller);
    assert.ok(start, `caller ${caller} is not queued for the lock`);
    start();
  }
}

test('trace replay: CredentialRefresh model traces match createCredentialRefresher', async () => {
  assert.ok(traceFiles.length > 0, 'no CredentialRefresh ITF traces found');
  const descriptor = Object.getOwnPropertyDescriptor(globalThis, 'navigator');
  let steps = 0;
  try {
    for (const file of traceFiles) {
      const states = (JSON.parse(readFileSync(file, 'utf8')).states as Record<string, Itf>[]).map(decode);
      const locks = new ReplayLocks();
      Object.defineProperty(globalThis, 'navigator', { value: { locks }, configurable: true, writable: true });
      let vault: string | null = credential(states[0]!.vault);
      const sent = new Map<number, number>();
      const refreshing = new Map<number, { grant: number; resolve: (value: string) => void; reject: (error: Error) => void }>();
      const active = new Set<number>();
      const refreshers = new Map([...states[0]!.callers.keys()].map(c => [c, createCredentialRefresher({
        lockName: 'trace-replay-refresh',
        readCredential: () => vault,
        saveCredential: value => { vault = value; },
        reconnectError: () => new Error('reconnect required'),
      })]));

      for (let i = 1; i < states.length; i++) {
        const before = states[i - 1]!;
        const after = states[i]!;
        const where = `${file.pathname.split('/').pop()} step ${i}`;
        for (const [c, now] of after.callers) {
          const was = before.callers.get(c)!;
          if (was.pc === 'idle' && now.pc === 'queued') {
            // begin(c, t): the caller asks to refresh from credential t.
            active.add(c);
            locks.current = c;
            const refresh = () => new Promise<string>((resolve, reject) => {
              sent.set(now.start, (sent.get(now.start) ?? 0) + 1);
              refreshing.set(c, { grant: now.start, resolve, reject });
            });
            void refreshers.get(c)!.refreshed(credential(now.start), refresh)
              .catch(() => undefined)
              .finally(() => { active.delete(c); refreshing.delete(c); });
            locks.current = 0;
          } else if (was.pc === 'queued' && now.pc !== 'queued') {
            locks.grant(c); // acquire(c)
          } else if (was.pc === 'refreshing' && now.pc === 'idle') {
            const pending = refreshing.get(c);
            assert.ok(pending, `${where}: caller ${c} has no refresh in flight`);
            if (after.nextId > before.nextId) pending.resolve(credential(before.nextId)); // respond(c)
            else { // refreshFails(c): the request never reached the provider
              sent.set(pending.grant, sent.get(pending.grant)! - 1);
              pending.reject(new Error('offline'));
            }
          }
        }
        const callerMoved = [...after.callers].some(([c, now]) => now.pc !== before.callers.get(c)!.pc);
        if (!callerMoved && after.vault !== before.vault) {
          vault = after.vault === 0 ? null : credential(after.vault); // reconnect or disconnect
        }
        await flush();

        assert.equal(idOf(vault), after.vault, `${where}: vault`);
        for (const [grant, count] of after.sent) assert.equal(sent.get(grant) ?? 0, count, `${where}: sends of grant ${grant}`);
        assert.equal(locks.holder, after.lock, `${where}: lock holder`);
        for (const [c, now] of after.callers) {
          const phase = !active.has(c) ? 'idle' : refreshing.has(c) ? 'refreshing' : 'queued';
          assert.equal(phase, now.pc, `${where}: caller ${c} phase`);
        }
        steps++;
      }
    }
  } finally {
    if (descriptor) Object.defineProperty(globalThis, 'navigator', descriptor);
    else delete (globalThis as { navigator?: unknown }).navigator;
  }
  assert.ok(steps > 0);
});
