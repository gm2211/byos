# BYOS repository instructions

- This repository owns reusable BYOS behavior. Consumers must not patch vendored package source or generated bundles; change the kit here, then sync a pinned commit.
- Keep application branding, storage namespaces, session lookup, relay routes, provider selection, and policy gates in consumer bindings. Use existing options, localized strings, headless hooks, and scoped `--byos-*` tokens before adding APIs.
- `@byos/commands` is the shared command palette. It is application UI, not provider behavior, so keep it free of `@byos/core` imports and credentials; applications own their commands, assistant, and icons.
- Reusable provider quick-settings layout, connection-state copy, and picker defaults belong to `@byos/react`; consumers bind provider metadata, settings navigation, and reconnect actions through props.
- Preserve default behavior when extending customization. Validate independent namespaces and custom bindings with synthetic credentials; never include real credentials in commands, output, tests, logs, or commits.
- Browser adapters retain their existing browser-owned credential boundary. The legacy `@byos/codex` adapter still uses verified browser TLS and the bounded ciphertext relay; never add a plaintext fallback to that transport.
- `@byos/server` `createChatGptWebsiteIdentity` is the identity-only website OpenID Connect helper for OpenAI-provisioned commercial partner clients; it remains disabled without the approved client ID and exact callback, and never exposes OAuth tokens. This identity sign-in does not grant ChatGPT plan use. `@byos/chatgpt-local` is the separate official plan-use Sign in with ChatGPT path for a user-owned local runtime. It owns OAuth and calls the public OpenAI Responses API over ordinary verified HTTPS, without the browser TLS relay. Keep its tokens in the OS credential store (macOS Keychain by default), never browser storage, persistent plaintext, command arguments, consumer workspace documents, or hosted application servers. UI bindings receive public connection metadata and model output only. Paid or remotely hosted use requires the applicable OpenAI approval; this local adapter does not grant it.
- Browser ChatGPT plan boundary (approved by Giulio, 2026-11-20): `@byos/codex` `chatgptPlan` runs the same official flow in a page with a pasted loopback callback. Its credential lives in the site's browser vault like the other browser adapters, and every request goes browser to `auth.openai.com` or `api.openai.com` directly: never through a host server, relay or log. The Keychain-only rule above still binds `@byos/chatgpt-local`. Do not reuse the Codex client ID inside `chatgptPlan`, add a host token route, or claim live OpenAI acceptance or hosted eligibility from synthetic tests.
- Default browser ChatGPT sign-in (Giulio, 2026-11-21): `@byos/codex` `chatgpt()` offers the device-code `codex()` path first and `chatgptPlan` as the fallback, dispatching each stored credential to the adapter that made it. The code path keeps the browser TLS and ciphertext relay boundary above, with no plaintext fallback. Keep the official path reachable whenever the code path is offered, and keep it the only path when the host has no relay.
- Claude token relay boundary: Anthropic's OAuth token endpoint refuses browsers, so `@byos/server` `createClaudeTokenRelay` forwards only the Claude Code client's authorization-code and refresh grants to the fixed `CLAUDE_TOKEN_URL` and returns a filtered response. It never stores or logs a grant or token, accepts no other destination or grant shape, and is the only place a Claude credential crosses a host server (approved 2026-11-01). Inference stays browser to `api.anthropic.com`, either by `fetch` or, because Anthropic refuses plan tokens on calls from a web page, inside browser TLS through the ciphertext `claude-api` destination (Messages and the model list only). Do not widen the allowlist, add logging, or document the paste-code flow as live-verified.
- Grok token boundary: a Grok refresh grant travels only browser to `auth.x.ai` inside browser TLS through the ciphertext `xai-auth` destination, or Node/native directly to `auth.x.ai`; never through a plaintext host relay. Grok plan inference (a SuperGrok sign-in's model list and chat) goes browser to `cli-chat-proxy.grok.com` inside browser TLS through the ciphertext `grok-api` destination (Responses, chat completions, the model list and stored-response reads only), because api.x.ai bills API credits instead and the CLI host answers no browser origin. The device-code broker is the existing one-time handshake exception. xAI constants and conformance vectors live in `@byos/core` (`xai-oauth.ts`, `conformance/xai-oauth.json`); tests are synthetic, so never claim live xAI success.
- Readable provider tokens, raw provider errors, and TLS keys must never enter diagnostics, persisted checkpoints, analytics, or unrelated backend tools. Browser-adapter provider payloads stay browser-owned. The opt-in local ChatGPT runtime may handle prompts and results needed for the requested inference, but must not log them or expose credentials. Model output is application data, not a safe diagnostic.
- Run `npm ci`, `npm run check` and `npm run lint` before publishing changes. The Specify gate (`formal/specify.json`, policy strict) reads the JUnit reports `npm test` and `npm run lint` write under `reports/junit`; keep requirements in `openspec/specs` bound to the files they cover. Root workspace order keeps core before its consumers. Verify both TypeScript-package and static-bundle consumers when sync tooling changes.
- Keep `README.md`, package READMEs, `docs/customization.md`, and `consumers.json` current. Document the concrete capability and limits; do not claim authenticated provider success from synthetic tests.
- Commit scoped changes, push a `codex/` branch (use `codex-` if the remote already has a conflicting `codex` branch), and create a PR. Merge after checks pass. The kit has no production deployment; consumers follow their own release procedures.


<!-- specify:begin:formal-workflow -->
## Formal properties (Specify)

Use `./formal/specify capabilities` and `./formal/specify guide` for current commands and examples.
Run `./formal/specify discover` to inventory existing evidence and `./formal/specify status` to choose one gap.
For “assess this repo using specify”, complete adoption unless the user requests a read-only
review. The `assess` command itself stays read-only. Verify the latest official release archive
against SHA256SUMS, compare capabilities and use that release to preview `upgrade --dry-run`,
review and apply `upgrade`, or run `init` for a new project. Preserve customizations. Adopt
applicable features including CI, hooks and PR previews. Check the installed version and run
`doctor`, the full gate below and report any exclusions with reasons. To bring the project to the
current guidance in one step, run the release's `converge` and repeat until it exits 0. It applies
upgrades and configuration defaults and lists each remaining item with an id and a next command.
Use `converge --verify` to move the gate policy toward strict and `--tighten` once it runs clean.

Install verification tools during onboarding, not later. `init`, `upgrade` and `doctor` list each
required tool under `toolchain`. Run `bash formal/install-tools.sh` to install pinned,
checksum-verified tools into `.specify/tools`, which the CLI puts on PATH. Do not use a package
manager such as brew. If a local install is blocked, keep the requirement, the architecture policy
and the gate policy unchanged. Never make a check optional or add a waiver because a tool is
missing locally. Make sure CI installs the tools (`init --ci` or `upgrade --ci`), and report the
blocked command.

Every production language needs a linter that CI and a hook run. `./formal/specify assess` and
`./formal/specify discover` list each language whose linter is missing or never run, with a setup step.
Set it up and read the linter's output before finishing. Specify does not run linters or read their
output.

Beyond common rules, encode project properties as static checks where the property is structural,
such as "handlers never call the database directly", "only the clock module reads system time" or
"library code never panics". Prefer an AST-based rule over grep: the language's linter
configuration first (Clippy `disallowed-methods`, ESLint `no-restricted-syntax`, Ruff `banned-api`),
then a custom rule (Dylint, a go/analysis analyzer for golangci-lint, an ESLint plugin) or
ast-grep and Semgrep for any language. `./formal/specify assess` lists the mechanism per language under
Project rules. Name the requirement in the rule's message, add a fixture that must fail and one that
must pass, and run the rules with the linter in CI and a hook. Keep the requirement's tests and
formal links: Specify does not read lint results. Record the rule, or `none` with a reason when a
linter is not a good fit, as `staticRule` on each new or changed row of the change review. Generate import boundaries from `.ael` with
`./formal/specify boundaries` rather than writing them by hand. Leave behavior that depends on values or
state to tests and models.

Review architecture separately with `./formal/specify assess`. Model boundaries in `.ael/`, bind
production sources, declare forbidden dependencies and add a negative control in `.ael/control.json`.
Check AEL in CI. For unsupported languages record a reviewed waiver with a reason.

When asked to use, install or upgrade Specify, run `./formal/specify assess` and pursue one important
gap in specification coverage or verification within scope. Check undocumented invariants and
paths that bypass verified functions. Compare available authorized read-only logs, metrics, traces
and incidents against current specs. Run `./formal/specify assess --observations events.jsonl` on
sanitized caller events. With no spec, omit requirement IDs and propose candidates. For linked
events add `--rules rules.json` with reviewed rules. Report intended, inferred, observed and
verified behavior separately, including sample size, freshness, blind spots and what improved.
Cite the caller, observation filename and applicable requirement ID. Label hypotheses explicitly.
If telemetry is missing, propose a query or measurement.

Run `./formal/specify investigate --deep` to examine a suspected bug. Confirm intent, reproduce the
counterexample through a production caller and keep a passing control. Preview
`./formal/specify capture --input finding.json` before writing a proposal. Review changed paths with
`./formal/specify drift`.

After committing, run `./formal/specify pr-spec --base origin/main --format markdown` with the fetched
PR target. Include the marked preview in the PR description even without CI. After pushes, pass
`--body current.md` with the latest description and use the output to update it. Preserve other
text and review the result before publishing.

For an offline HTML walkthrough, run `./formal/specify investigate --walkthrough --deep`.
Trace one user action through requirements, callers and counterexamples. Cite sources, distinguish
declared checks from results and flag evidence gaps.

Use `./formal/specify guide --workflow design` to review contrasting examples, decisions and open questions.
Save Markdown drafts with `./formal/specify design --area <area> --change <name> --save`. Propose them
for review before accepting an agreed revision with its decision source.

Run `./formal/specify start "task description"` before editing. Reconcile each affected behavior with
`./formal/specify review --base origin/main` using the fetched target. Generate a draft with `--template`
and complete the review record (in the reviewRecords folder, else formal/review.json) with specific reasons and passing test selectors. Investigate new
symbols even in linked files. Treat unresolved rows as open work. Never edit intent to clear review.

Review inferred properties with the owner. Update OpenSpec requirements before changing behavior.
Use `./formal/specify impact --base origin/main` with the project's target branch to find affected
requirements. Link production callers with `Implementation:`, native harnesses with `Test-source:`,
imported contracts with `Dependency:` and tests with `Verify: test`. Attach checked `Evidence:`
for `conform`, `refine` or `mutate`. Include a matching OpenSpec delta in the same diff when
changing intent, selectors, bounds or bindings. A passing `Verify: test` covers a requirement
under strict. Mark a requirement `Invariant: yes` when it must also have a `Formal:` model. Add
`Formal: none (reason)` only to an invariant or a requirement with no test. Delete waivers that
`converge` lists as redundant. Never introduce a verification exemption to silence a finding.
For positive Quint properties include a negative case with `expect=fails`.
Distinguish observed results from hypothetical counterexamples. Run native tests to refresh reports.
Regenerate configured receipts with `./formal/specify receipt` after fresh runs.

Before pushing or finishing, run `./formal/specify gate --base <ref> --no-cache` locally with the
target branch or commit. Quick hooks skip test reports. Do not assume CI will run.
Review link changes before refreshing the lock.
Report proof scope, model checks, implementation tests and remaining gaps separately.
Use `./formal/specify doctor` to check installation drift.
<!-- specify:end:formal-workflow -->
