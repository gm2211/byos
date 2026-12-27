// Project rule: Requirement "Browser TLS engine never panics on input".
//
// Runs Clippy's unwrap_used, expect_used and panic lints over the engine's library code
// (`--lib`, so `#[cfg(test)]` code is exempt), after checking the rule against its own
// fixtures. The levels and the one reviewed exception live here rather than in lib.rs or
// Cargo.toml because packages/browser-tls/engine/build-manifest.json pins the hash of both:
// an `#[allow]` there would require rebuilding the reviewed WASM engine.
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const REQUIREMENT = 'Requirement "Browser TLS engine never panics on input"';
const LINTS = ['clippy::unwrap_used', 'clippy::expect_used', 'clippy::panic'];
// Infallible: a static TLS 1.3 list against the pinned ring provider, with no input involved.
const REVIEWED = ['.expect("TLS 1.3 supported by pinned provider")'];

const path = (relative) => fileURLToPath(new URL(relative, import.meta.url));

function violations(crate) {
  const result = spawnSync(
    'cargo',
    [
      '+1.94.1', 'clippy', '--locked', '--lib', '--message-format=json',
      '--manifest-path', path(`${crate}/Cargo.toml`),
      '--', ...LINTS.flatMap((lint) => ['-W', lint]),
    ],
    {
      encoding: 'utf8',
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, CARGO_TARGET_DIR: path('../packages/browser-tls/rust/target/panic-rule') },
    },
  );
  if (result.status !== 0) throw new Error(`cargo clippy failed for ${crate}:\n${result.error ?? result.stderr}`);
  return result.stdout
    .split('\n')
    .filter((line) => line.startsWith('{'))
    .map((line) => JSON.parse(line).message)
    .filter((message) => message && LINTS.includes(message.code?.code))
    .filter((message) => {
      const source = message.spans.flatMap((span) => span.text.map((line) => line.text)).join('\n');
      return !REVIEWED.some((reviewed) => source.includes(reviewed));
    });
}

const bad = new Set(violations('fixtures/rust-panic-bad').map((message) => message.code.code));
const missed = LINTS.filter((lint) => !bad.has(lint));
if (missed.length) throw new Error(`${REQUIREMENT}: the failing fixture did not trigger ${missed.join(', ')}`);
if (violations('fixtures/rust-panic-good').length) throw new Error(`${REQUIREMENT}: the passing fixture failed`);

const found = violations('../packages/browser-tls/rust');
for (const message of found) console.error(message.rendered);
if (found.length) {
  console.error(`${REQUIREMENT}: ${found.length} violation(s) in the engine's library code.`);
  process.exit(1);
}
console.log(`${REQUIREMENT}: passed.`);
