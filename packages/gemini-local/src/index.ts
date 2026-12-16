/** Node-only Gemini (Google AI Pro/Ultra) client. Every Google call is made by Google's own, unmodified
 *  Antigravity CLI (`agy`); this package only signs it in, keeps its sign-in in the Keychain, and lends it to each
 *  run in a private throwaway HOME. It never calls a Google endpoint itself. */
import { spawn, type ChildProcess } from 'node:child_process';
import { lstat, mkdir, mkdtemp, readdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { GeminiError, checkSignal } from './errors.js';
import { keychainStore, processLock, type CredentialStore } from './storage.js';
export { GeminiError, type GeminiErrorCode } from './errors.js';
export type { CredentialStore } from './storage.js';

/** Where `agy` keeps its sign-in under HOME when the OS keyring refuses it. */
export const AGY_TOKEN_FILE = '.gemini/antigravity-cli/antigravity-oauth-token';
/** A lent sign-in must stay good this long; nearer its expiry, `agy` refreshes it first. */
export const TOKEN_MARGIN_MS = 20 * 60_000;
/** The expiry a stand-in names: one `agy` never reaches, so it never tries to refresh. */
const STAND_IN_EXPIRY = '2999-01-01T00:00:00Z';
const MAX_SIGN_IN = 64 * 1024;
const MAX_IMAGE = 32 * 1024 * 1024;
const GOOGLE_LINK = /https:\/\/accounts\.google\.com\/o\/oauth2\/[^\s"'<>]+/;

export type GeminiAccount = { label: string };
export type GeminiStatus = { connected: boolean; account?: GeminiAccount };
export type GeminiImage = { bytes: Uint8Array; mime: 'image/png' | 'image/jpeg' | 'image/gif' | 'image/webp' };
export type GeminiImageRequest = {
  prompt: string; n?: number; size?: '1024x1024' | '1536x1024' | '1024x1536';
  /** An `agy --model` value; the CLI's default image model when omitted. */
  model?: string; timeoutMs?: number; signal?: AbortSignal;
};
export type GeminiClientOptions = {
  appName: string; namespace: string;
  /** The `agy` executable. Default: `agy` on PATH. */
  agyPath?: string;
  credentialStore?: CredentialStore;
  /** Private directory for nonsecret inter-process lock files only. */
  storageDirectory?: string;
  /** Parent of the throwaway homes and working directories. Default: the OS temp directory. */
  tempDirectory?: string;
  now?: () => number;
};
export interface GeminiClient {
  status(): Promise<GeminiStatus>;
  /** Starts `agy login --no-browser` and returns Google's sign-in link. Google then shows a code to paste back.
   *  The CLI waits about five minutes for it. */
  beginSignIn(options?: { signal?: AbortSignal }): Promise<{ url: string }>;
  /** Hands the pasted code to `agy`; on success the sign-in it wrote moves into protected storage. */
  completeSignIn(code: string, signal?: AbortSignal): Promise<GeminiStatus>;
  cancelSignIn(): Promise<void>;
  disconnect(): Promise<void>;
  /** Draws with the CLI's own image tool on the signed-in plan. Only files that start like a PNG, JPEG, GIF or
   *  WebP come back. The run's home holds a stand-in: the access token only, no refresh or identity token. */
  generateImages(request: GeminiImageRequest): Promise<{ images: GeminiImage[] }>;
}

type State = { version: 1; signIn?: string };
const rec = (x: unknown): x is Record<string, unknown> => !!x && typeof x === 'object' && !Array.isArray(x);
const str = (x: unknown, max = 32_768): x is string => typeof x === 'string' && x.trim().length > 0 && x.length <= max;

/** A usable `agy` sign-in: a `token` with an `access_token`, and an `auth_method`. `{"token":null}` is not one. */
export function validSignIn(raw: string): boolean {
  if (raw.length > MAX_SIGN_IN) return false;
  try { const d: unknown = JSON.parse(raw); return rec(d) && rec(d.token) && str(d.token.access_token) && str(d.auth_method, 200); }
  catch { return false; }
}
function tokenOf(raw: string): { access: string; expiresAt?: number } {
  const d = JSON.parse(raw) as { token: Record<string, unknown> };
  const at = typeof d.token.expiry === 'string' ? Date.parse(d.token.expiry) : NaN;
  return { access: String(d.token.access_token).trim(), ...(Number.isFinite(at) ? { expiresAt: at } : {}) };
}
/** `raw` with its token cut to the access token, an expiry agy never reaches, and no refresh or identity token. */
export function standInSignIn(raw: string): string {
  const d = JSON.parse(raw) as Record<string, unknown> & { token: Record<string, unknown> };
  const tokenType = str(d.token.token_type, 100) ? d.token.token_type : 'Bearer';
  return JSON.stringify({ ...d, token: { access_token: tokenOf(raw).access, token_type: tokenType, expiry: STAND_IN_EXPIRY } });
}
function labelOf(raw: string): string {
  const d = JSON.parse(raw) as Record<string, unknown>;
  return str(d.id_token_email, 320) ? d.id_token_email.trim() : 'Google AI subscription';
}
function parseState(raw: string | null): State {
  if (raw === null) return { version: 1 };
  try {
    const s: unknown = JSON.parse(raw);
    if (!rec(s) || s.version !== 1 || (s.signIn !== undefined && (typeof s.signIn !== 'string' || !validSignIn(s.signIn)))) throw new Error();
    return s as State;
  } catch { throw new GeminiError('storage-unavailable'); }
}
export function imageMime(b: Uint8Array): GeminiImage['mime'] | undefined {
  const at = (s: string, o = 0) => s.split('').every((c, i) => b[o + i] === c.charCodeAt(0));
  if (b.length >= 8 && b[0] === 0x89 && at('PNG\r\n\x1a\n', 1)) return 'image/png';
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (at('GIF87a') || at('GIF89a')) return 'image/gif';
  if (b.length > 12 && at('RIFF') && at('WEBP', 8)) return 'image/webp';
  return undefined;
}
/** The instruction an image run gets: draw, save in the current directory, touch nothing else. */
export function imageInstruction(prompt: string, n: number, size?: GeminiImageRequest['size']): string {
  const shape = size === '1024x1024' ? ' Make each image square (1:1).' : size === '1536x1024' ? ' Make each image landscape (3:2).' : size === '1024x1536' ? ' Make each image portrait (2:3).' : '';
  const names = Array.from({ length: n }, (_, i) => `image-${i + 1}.png`).join(', ');
  const one = n === 1;
  return `Use your image generation tool to make exactly ${n} image${one ? '' : 's'} from the prompt below.${shape} Save ${one ? 'it' : 'them'} in the current directory as ${names}. Do not edit any other file, run commands or do anything else; when the image${one ? ' is' : 's are'} saved, reply only with the word done.\n\nPrompt:\n${prompt}`;
}
/** Which fixed error a failed run's own words point to. The words themselves never leave this function. */
function classify(said: string): GeminiError {
  if (/not eligible|verify your account/i.test(said)) return new GeminiError('not-eligible');
  if (/unauthenticated|not signed in|sign in|log ?in|invalid_grant|\b401\b/i.test(said)) return new GeminiError('reconnect-required');
  return new GeminiError('unavailable');
}

type Pending = { child: ChildProcess; home: string; said: () => string; exit: Promise<number | null> };

export function createGeminiClient(options: GeminiClientOptions): GeminiClient {
  if (!str(options.appName, 100) || !/^[a-zA-Z0-9][a-zA-Z0-9._-]{0,99}$/.test(options.namespace)) throw new TypeError('A valid appName and namespace are required.');
  const store = options.credentialStore ?? keychainStore(options.namespace);
  const locked = processLock(options.namespace, options.storageDirectory);
  const agy = options.agyPath ?? 'agy', temp = options.tempDirectory ?? tmpdir(), now = options.now ?? Date.now;
  let pending: Pending | undefined;
  let runs: Promise<unknown> = Promise.resolve();
  /** One `agy` run at a time in this process. */
  const serial = <T>(run: () => Promise<T>): Promise<T> => { const next = runs.then(run, run); runs = next.catch(() => {}); return next; };
  const load = async () => { try { return parseState(await store.read()); } catch { throw new GeminiError('storage-unavailable'); } };
  const save = async (s: State) => { try { await store.write(JSON.stringify(s)); } catch { throw new GeminiError('storage-unavailable'); } };
  const statusOf = (s: State): GeminiStatus => s.signIn ? { connected: true, account: { label: labelOf(s.signIn) } } : { connected: false };

  async function privateDir(prefix: string): Promise<string> {
    await mkdir(temp, { recursive: true });
    const dir = await mkdtemp(join(temp, prefix));
    await mkdir(join(dir, '.gemini/antigravity-cli'), { recursive: true, mode: 0o700 });
    return dir;
  }
  async function home(signIn?: string): Promise<string> {
    const dir = await privateDir('byos-agy-');
    if (signIn !== undefined) await writeFile(join(dir, AGY_TOKEN_FILE), signIn, { mode: 0o600, flag: 'wx' });
    return dir;
  }
  /** The sign-in agy left in `dir`: a regular file this user owns, never a link. */
  async function signInIn(dir: string): Promise<string | undefined> {
    const path = join(dir, AGY_TOKEN_FILE);
    try {
      const st = await lstat(path);
      if (!st.isFile() || (process.getuid && st.uid !== process.getuid()) || st.size > MAX_SIGN_IN) return undefined;
      const raw = (await readFile(path, 'utf8')).trim();
      return validSignIn(raw) ? raw : undefined;
    } catch { return undefined; }
  }
  /** Runs agy with only PATH, HOME and LANG: nothing else from this process's environment reaches it. */
  function run(args: string[], homeDir: string, cwd: string, stdin: 'pipe' | 'ignore'): { child: ChildProcess; said: () => string; exit: Promise<number | null> } {
    const env: NodeJS.ProcessEnv = { HOME: homeDir, PATH: process.env.PATH ?? '/usr/bin:/bin', ...(process.env.LANG ? { LANG: process.env.LANG } : {}) };
    const child = spawn(agy, args, { cwd, env, stdio: [stdin, 'pipe', 'pipe'] });
    let said = '';
    const hear = (chunk: Buffer) => { said = (said + chunk.toString('utf8')).slice(-16_000); };
    child.stdout?.on('data', hear); child.stderr?.on('data', hear);
    const exit = new Promise<number | null>((resolve, reject) => {
      child.once('error', (error: NodeJS.ErrnoException) => reject(error.code === 'ENOENT' ? new GeminiError('not-installed') : new GeminiError('unavailable', { cause: error })));
      child.once('close', code => resolve(code));
    });
    exit.catch(() => {});
    return { child, said: () => said, exit };
  }
  async function wait<T>(p: Promise<T>, ms: number, signal: AbortSignal | undefined, child: ChildProcess): Promise<T> {
    let timer: NodeJS.Timeout | undefined, onAbort: (() => void) | undefined;
    try {
      return await Promise.race([
        p,
        new Promise<never>((_, reject) => { timer = setTimeout(() => { child.kill('SIGKILL'); reject(new GeminiError('timeout')); }, ms); }),
        new Promise<never>((_, reject) => {
          onAbort = () => { child.kill('SIGKILL'); reject(new GeminiError('canceled')); };
          if (signal?.aborted) onAbort(); else signal?.addEventListener('abort', onAbort, { once: true });
        }),
      ]);
    } finally { clearTimeout(timer); if (onAbort) signal?.removeEventListener('abort', onAbort); }
  }
  async function endSignIn(p: Pending): Promise<void> {
    if (pending === p) pending = undefined;
    p.child.kill('SIGKILL');
    await rm(p.home, { recursive: true, force: true });
  }
  /** A sign-in good for TOKEN_MARGIN_MS more. Nearer its expiry, `agy usage --json` (no prompt) refreshes it in a
   *  home that holds the real sign-in, and what it leaves goes back into storage. */
  async function current(signal?: AbortSignal): Promise<string> {
    return locked(async () => {
      const s = await load();
      if (!s.signIn) throw new GeminiError('reconnect-required');
      const fresh = (raw: string) => { const t = tokenOf(raw); return t.expiresAt === undefined || t.expiresAt - now() > TOKEN_MARGIN_MS; };
      if (fresh(s.signIn)) return s.signIn;
      const dir = await home(s.signIn);
      try {
        const r = run(['usage', '--json'], dir, dir, 'ignore');
        await wait(r.exit, 60_000, signal, r.child);
        const after = await signInIn(dir);
        if (after && after !== s.signIn) { s.signIn = after; await save(s); }
        if (!after || !fresh(after)) throw new GeminiError('reconnect-required');
        return after;
      } finally { await rm(dir, { recursive: true, force: true }); }
    }, signal);
  }

  return {
    async status() { return statusOf(await load()); },
    async beginSignIn({ signal } = {}) {
      checkSignal(signal);
      if (pending) throw new GeminiError('busy');
      const dir = await home();
      const r = run(['login', '--no-browser'], dir, dir, 'pipe');
      const p: Pending = { child: r.child, home: dir, said: r.said, exit: r.exit };
      pending = p;
      // agy gives up after about five minutes; its home goes with it.
      r.exit.then(() => { if (pending === p && !p.child.stdin?.writableEnded) void endSignIn(p); }, () => void endSignIn(p));
      try {
        const url = await wait(new Promise<string>((resolve, reject) => {
          const look = () => { const m = GOOGLE_LINK.exec(r.said()); if (m) resolve(m[0]); };
          r.child.stdout?.on('data', look); r.child.stderr?.on('data', look);
          r.exit.then(() => reject(new GeminiError('unavailable')), reject);
        }), 45_000, signal, r.child);
        return { url };
      } catch (error) { await endSignIn(p); throw error; }
    },
    async completeSignIn(code, signal) {
      const p = pending;
      if (!p) throw new GeminiError('auth-failed');
      if (!str(code, 4096) || /\s/.test(code.trim())) throw new TypeError('Paste the code Google showed.');
      try {
        p.child.stdin?.end(`${code.trim()}\n`);
        const exit = await wait(p.exit, 120_000, signal, p.child);
        if (exit !== 0) { const e = classify(p.said()); throw e.code === 'not-eligible' ? e : new GeminiError('auth-failed'); }
        const raw = await signInIn(p.home);
        if (!raw) throw new GeminiError('auth-failed');
        return await locked(async () => { const s: State = { version: 1, signIn: raw }; await save(s); return statusOf(s); }, signal);
      } finally { await endSignIn(p); }
    },
    async cancelSignIn() { if (pending) await endSignIn(pending); },
    async disconnect() { await locked(async () => save({ version: 1 })); },
    async generateImages({ prompt, n = 1, size, model, timeoutMs = 300_000, signal }) {
      if (!str(prompt, 32_000)) throw new TypeError('A prompt is required.');
      if (!Number.isInteger(n) || n < 1 || n > 4) throw new TypeError('n must be 1 to 4.');
      if (model !== undefined && !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,99}$/.test(model)) throw new TypeError('Invalid model.');
      return serial(async () => {
        const signIn = await current(signal);
        const access = tokenOf(signIn).access;
        const dir = await home(standInSignIn(signIn)), cwd = await privateDir('byos-agy-run-');
        try {
          const args = ['-p', imageInstruction(prompt, n, size), '--output-format', 'json', '--mode', 'accept-edits', ...(model ? ['--model', model] : [])];
          const r = run(args, dir, cwd, 'ignore');
          await wait(r.exit, timeoutMs, signal, r.child);
          const files = [];
          for (const name of await readdir(cwd)) {
            const st = await lstat(join(cwd, name));
            if (st.isFile() && st.size <= MAX_IMAGE) files.push({ name, at: st.mtimeMs });
          }
          files.sort((a, b) => a.at - b.at || a.name.localeCompare(b.name));
          const images: GeminiImage[] = [];
          for (const f of files) {
            if (images.length >= n) break;
            const bytes = new Uint8Array(await readFile(join(cwd, f.name)));
            const mime = imageMime(bytes);
            if (mime) images.push({ bytes, mime });
          }
          if (images.length === 0) {
            const e = classify(r.said().replaceAll(access, ''));
            throw e.code === 'unavailable' ? new GeminiError('no-image') : e;
          }
          return { images };
        } finally {
          // Nothing the run left is kept: it never held the sign-in itself.
          await rm(dir, { recursive: true, force: true }); await rm(cwd, { recursive: true, force: true });
        }
      });
    },
  };
}
