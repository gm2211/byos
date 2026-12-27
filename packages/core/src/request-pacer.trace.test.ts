import assert from 'node:assert/strict';
import test from 'node:test';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
// Built output: the sources use NodeNext `.js` imports.
import { RequestPacer } from '../dist/index.js';

// Replays ITF traces of the Quint model formal/models/RequestPacer.qnt (module `RequestPacer`) through
// the production pacer. Each model step is either a request calling `start(lane, width)` (its status
// leaves "new") or a running request calling `finish(lane)` (its status becomes "done"); after every
// step the pacer's counters, queue length and the set and order of started requests must match the
// model state. Regenerate the committed traces with:
//   quint run --main=RequestPacer --max-samples=12 --n-traces=12 --max-steps=24 --seed=1 \
//     --out-itf='formal/models/traces/RequestPacer/t{seq}.itf.json' formal/models/RequestPacer.qnt
// Then drop `timestamp` and `description` from each file's `#meta` so the files are reproducible.
// Traces written by `specify trace export` (formal/traces/RequestPacer) are replayed too.

type Itf = { '#bigint': string } | string | boolean | Itf[] | { '#map': [Itf, Itf][] } | { [key: string]: Itf };
type Req = { status: string; lane: 'foreground' | 'background'; width: number };
type State = {
  foreground: number;
  background: number;
  waiters: number;
  reqs: Map<number, Req>;
  bgStarts: number[];
};

const num = (v: Itf): number => Number((v as { '#bigint': string })['#bigint']);

function decode(raw: Record<string, Itf>): State {
  const reqs = new Map<number, Req>();
  for (const [id, r] of (raw.reqs as { '#map': [Itf, Itf][] })['#map']) {
    const rec = r as Record<string, Itf>;
    reqs.set(num(id), { status: rec.status as string, lane: rec.lane as Req['lane'], width: num(rec.width) });
  }
  return {
    foreground: num(raw.foreground),
    background: num(raw.background),
    waiters: (raw.waiters as Itf[]).length,
    reqs,
    bgStarts: (raw.bgStarts as Itf[]).map(num),
  };
}

const root = new URL('../../../', import.meta.url);
const traceDirs = ['formal/models/traces/RequestPacer', 'formal/traces/RequestPacer']
  .map(dir => new URL(`${dir}/`, root))
  .filter(dir => existsSync(dir));
const traceFiles = traceDirs.flatMap(dir =>
  readdirSync(dir).filter(name => name.endsWith('.itf.json')).sort().map(name => new URL(name, dir)));

const flush = () => new Promise(resolve => setImmediate(resolve));

test('trace replay: RequestPacer model traces match the production pacer', async () => {
  assert.ok(traceFiles.length > 0, 'no RequestPacer ITF traces found');
  let steps = 0;
  for (const file of traceFiles) {
    const states = (JSON.parse(readFileSync(file, 'utf8')).states as Record<string, Itf>[]).map(decode);
    const pacer = new RequestPacer();
    const started = new Set<number>();
    const backgroundOrder: number[] = [];
    for (let i = 1; i < states.length; i++) {
      const before = states[i - 1]!;
      const after = states[i]!;
      for (const [id, req] of after.reqs) {
        const was = before.reqs.get(id)!;
        if (was.status === 'new' && req.status !== 'new') {
          void pacer.start(req.lane, req.width).then(() => {
            started.add(id);
            if (req.lane === 'background') backgroundOrder.push(id);
          });
        } else if (was.status === 'running' && req.status === 'done') {
          pacer.finish(req.lane);
        }
      }
      await flush();
      const where = `${file.pathname.split('/').pop()} step ${i}`;
      assert.equal(pacer.inFlightInForeground, after.foreground, `${where}: foreground`);
      assert.equal(pacer.inFlightInBackground, after.background, `${where}: background`);
      assert.equal(pacer.waitingInBackground, after.waiters, `${where}: waiting`);
      const expected = [...after.reqs].filter(([, r]) => r.status === 'running' || r.status === 'done').map(([id]) => id);
      assert.deepEqual([...started].sort(), expected.sort(), `${where}: started requests`);
      assert.deepEqual(backgroundOrder, after.bgStarts, `${where}: background start order`);
      steps++;
    }
  }
  assert.ok(steps > 0);
});
