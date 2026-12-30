import ael
import ael.impl
import ael.ref

# One component per package. Boundaries follow AGENTS.md; lint exports are generated from the forbids below.

ael.Decision("core_is_base") {
    title = "Core is the base package"
    statement = "Core must not depend on any other BYOS package."
    rationale = "The root workspace order builds core before its consumers."
    governs = [ref.component("core")]
}

ael.Decision("commands_no_providers") {
    title = "Command palette stays free of providers"
    statement = "The command palette must not import core or any provider package."
    rationale = "AGENTS.md: the palette is application UI, so it holds no core imports and no credentials."
    governs = [ref.component("commands")]
}

ael.Decision("browser_no_node") {
    title = "Browser packages stay out of hosts and Node runtimes"
    statement = "Browser packages must not import server helpers or Node-local runtimes."
    rationale = "Browser adapters keep their browser-owned credential boundary, and local runtime tokens never reach browser code."
    governs = [ref.component("providers"), ref.component("browser_tls"), ref.component("codex"), ref.component("react")]
}

ael.Decision("server_no_browser") {
    title = "Server helpers stay out of browser UI and adapters"
    statement = "Server helpers must not import the React, palette, provider or Codex packages."
    rationale = "Provider payloads and credentials stay browser-owned, apart from the narrow relays."
    governs = [ref.component("server")]
}

ael.Decision("local_no_ui") {
    title = "Local runtimes stay headless"
    statement = "Local runtimes must not import the React or palette packages or server helpers."
    rationale = "UI bindings receive public connection metadata only, and local tokens never reach hosted application servers."
    governs = [ref.component("chatgpt_local"), ref.component("claude_local"), ref.component("grok_local"), ref.component("gemini_local"), ref.component("mlx_local")]
}

ael.Decision("chatgpt_local_direct") {
    title = "Local ChatGPT uses ordinary HTTPS"
    statement = "The local ChatGPT runtime must not import the browser TLS relay transport or the browser Codex adapter."
    rationale = "AGENTS.md: it calls the public Responses API over ordinary verified HTTPS."
    governs = [ref.component("chatgpt_local")]
}

ael.Component("core") {
    title = "Core"
    statement = "Holds the browser-owned credential vault, provider protocol constants and catalogs, with Swift parity sources."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("commands")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("providers")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("browser_tls")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("codex")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("core_is_base")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("core_is_base")] },
    ]
}

ael.Component("commands") {
    title = "Command palette"
    statement = "Provides the framework-free command palette without credentials or provider calls."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("core")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("providers")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("browser_tls")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("codex")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("commands_no_providers")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("commands_no_providers")] },
    ]
}

ael.Component("providers") {
    title = "Browser providers"
    statement = "Adapts provider sign-in and inference for the browser."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("browser_no_node")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("browser_tls") {
    title = "Browser TLS"
    statement = "Runs verified TLS in the browser over a ciphertext-only relay."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("browser_no_node")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("codex") {
    title = "Codex adapter"
    statement = "Signs in to ChatGPT from the browser and runs Codex or official plan requests."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("browser_no_node")] },
    ]
    uses = [ref.component("core_specifier"), ref.component("providers_specifier")]
}

ael.Component("react") {
    title = "React bindings"
    statement = "Renders provider settings, pickers and the command palette for React hosts."
    forbids = [
        ael.Forbid(ref.component("node_builtins")) { per = [ref.decision("browser_no_node_builtins")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("chatgpt_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("claude_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("grok_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("gemini_local")) { per = [ref.decision("browser_no_node")] },
        ael.Forbid(ref.component("mlx_local")) { per = [ref.decision("browser_no_node")] },
    ]
    uses = [ref.component("core_specifier"), ref.component("commands_specifier")]
}

ael.Component("server") {
    title = "Server helpers"
    statement = "Hosts the ciphertext relay, device-code broker, Claude token relay and website identity helpers."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("server_no_browser")] },
        ael.Forbid(ref.component("providers")) { per = [ref.decision("server_no_browser")] },
        ael.Forbid(ref.component("codex")) { per = [ref.decision("server_no_browser")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("server_no_browser")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("chatgpt_local") {
    title = "Local ChatGPT runtime"
    statement = "Runs the official ChatGPT plan sign-in and Responses calls in a user-owned Node process."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("browser_tls")) { per = [ref.decision("chatgpt_local_direct")] },
        ael.Forbid(ref.component("codex")) { per = [ref.decision("chatgpt_local_direct")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("local_no_ui")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("claude_local") {
    title = "Local Claude runtime"
    statement = "Runs Claude sign-in and inference in a user-owned Node process."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("local_no_ui")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("grok_local") {
    title = "Local Grok runtime"
    statement = "Runs Grok sign-in and inference in a user-owned Node process."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("local_no_ui")] },
    ]
    uses = [ref.component("core_specifier")]
}

ael.Component("gemini_local") {
    title = "Local Gemini runtime"
    statement = "Runs Gemini access in a user-owned Node process."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("local_no_ui")] },
    ]
}

ael.Component("mlx_local") {
    title = "Local MLX runtime"
    statement = "Runs on-device inference on Apple silicon through a Swift helper."
    forbids = [
        ael.Forbid(ref.component("commands")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("react")) { per = [ref.decision("local_no_ui")] },
        ael.Forbid(ref.component("server")) { per = [ref.decision("local_no_ui")] },
    ]
    uses = [ref.component("core_specifier"), ref.component("providers_specifier")]
}

ael.Component("package_build") {
    title = "Package build tooling"
    statement = "Node build and verification scripts that ship beside browser packages (palette bundles and styles, the TLS engine build and verifier). They run in Node at build time and are never bundled for the browser."
}
impl.Bind(ref.component("package_build")) { owns = [impl.glob("packages/commands/*.mjs"), impl.glob("packages/browser-tls/scripts/**")] }

ael.Component("scripts") {
    title = "Repository scripts and tooling"
    statement = "Vendor pinned packages into consumers and verify the TLS engine."
    uses = [ref.component("browser_tls")]
}

ael.Component("examples") {
    title = "Examples"
    statement = "Demonstrate consumer bindings for the React and local ChatGPT packages."
}

impl.Bind(ref.component("core")) { owns = [impl.glob("packages/core/src/**"), impl.glob("packages/core/swift/**")] }
impl.Bind(ref.component("commands")) { owns = [impl.glob("packages/commands/src/**")] }
impl.Bind(ref.component("providers")) { owns = [impl.glob("packages/providers/src/**")] }
impl.Bind(ref.component("browser_tls")) { owns = [impl.glob("packages/browser-tls/src/**"), impl.glob("packages/browser-tls/engine/**"), impl.glob("packages/browser-tls/rust/**")] }
impl.Bind(ref.component("codex")) { owns = [impl.glob("packages/codex/src/**")] }
impl.Bind(ref.component("react")) { owns = [impl.glob("packages/react/src/**")] }
impl.Bind(ref.component("server")) { owns = [impl.glob("packages/server/src/**")] }
impl.Bind(ref.component("chatgpt_local")) { owns = [impl.glob("packages/chatgpt-local/src/**")] }
impl.Bind(ref.component("claude_local")) { owns = [impl.glob("packages/claude-local/src/**")] }
impl.Bind(ref.component("grok_local")) { owns = [impl.glob("packages/grok-local/src/**")] }
impl.Bind(ref.component("gemini_local")) { owns = [impl.glob("packages/gemini-local/src/**")] }
impl.Bind(ref.component("mlx_local")) { owns = [impl.glob("packages/mlx-local/src/**"), impl.glob("packages/mlx-local/scripts/**"), impl.glob("packages/mlx-local/swift/**"), impl.glob("packages/mlx-local/test-fixtures/**")] }
impl.Bind(ref.component("scripts")) { owns = [impl.glob("scripts/*.mjs"), impl.glob("eslint.config.mjs"), impl.glob("lint/**")] }
impl.Bind(ref.component("examples")) { owns = [impl.glob("examples/**")] }

# AEL does not resolve npm workspace specifiers to their source files. Each published name is an external child of
# its package, so a forbid on the package also covers bare `@byos/<name>` imports.
ael.Component("core_specifier") {
    title = "@byos/core specifier"
    statement = "The published @byos/core package name."
    external = True
    parent = ref.component("core")
}
impl.Bind(ref.component("core_specifier")) { packages = ["@byos/core"] }
ael.Component("commands_specifier") {
    title = "@byos/commands specifier"
    statement = "The published @byos/commands package name."
    external = True
    parent = ref.component("commands")
}
impl.Bind(ref.component("commands_specifier")) { packages = ["@byos/commands"] }
ael.Component("providers_specifier") {
    title = "@byos/providers specifier"
    statement = "The published @byos/providers package name."
    external = True
    parent = ref.component("providers")
}
impl.Bind(ref.component("providers_specifier")) { packages = ["@byos/providers"] }
ael.Component("browser_tls_specifier") {
    title = "@byos/browser-tls specifier"
    statement = "The published @byos/browser-tls package name."
    external = True
    parent = ref.component("browser_tls")
}
impl.Bind(ref.component("browser_tls_specifier")) { packages = ["@byos/browser-tls"] }
ael.Component("codex_specifier") {
    title = "@byos/codex specifier"
    statement = "The published @byos/codex package name."
    external = True
    parent = ref.component("codex")
}
impl.Bind(ref.component("codex_specifier")) { packages = ["@byos/codex"] }
ael.Component("react_specifier") {
    title = "@byos/react specifier"
    statement = "The published @byos/react package name."
    external = True
    parent = ref.component("react")
}
impl.Bind(ref.component("react_specifier")) { packages = ["@byos/react"] }
ael.Component("server_specifier") {
    title = "@byos/server specifier"
    statement = "The published @byos/server package name."
    external = True
    parent = ref.component("server")
}
impl.Bind(ref.component("server_specifier")) { packages = ["@byos/server"] }
ael.Component("chatgpt_local_specifier") {
    title = "@byos/chatgpt-local specifier"
    statement = "The published @byos/chatgpt-local package name."
    external = True
    parent = ref.component("chatgpt_local")
}
impl.Bind(ref.component("chatgpt_local_specifier")) { packages = ["@byos/chatgpt-local"] }
ael.Component("claude_local_specifier") {
    title = "@byos/claude-local specifier"
    statement = "The published @byos/claude-local package name."
    external = True
    parent = ref.component("claude_local")
}
impl.Bind(ref.component("claude_local_specifier")) { packages = ["@byos/claude-local"] }
ael.Component("grok_local_specifier") {
    title = "@byos/grok-local specifier"
    statement = "The published @byos/grok-local package name."
    external = True
    parent = ref.component("grok_local")
}
impl.Bind(ref.component("grok_local_specifier")) { packages = ["@byos/grok-local"] }
ael.Component("gemini_local_specifier") {
    title = "@byos/gemini-local specifier"
    statement = "The published @byos/gemini-local package name."
    external = True
    parent = ref.component("gemini_local")
}
impl.Bind(ref.component("gemini_local_specifier")) { packages = ["@byos/gemini-local"] }
ael.Component("mlx_local_specifier") {
    title = "@byos/mlx-local specifier"
    statement = "The published @byos/mlx-local package name."
    external = True
    parent = ref.component("mlx_local")
}
impl.Bind(ref.component("mlx_local_specifier")) { packages = ["@byos/mlx-local"] }

ael.Decision("browser_no_node_builtins") {
    title = "Browser packages never import Node built-ins"
    statement = "Production sources of the browser packages must not import a Node built-in module."
    rationale = "These packages ship in browser bundles; a Node built-in breaks the bundle or pulls host-only behavior into the page."
    governs = [ref.component("core"), ref.component("commands"), ref.component("providers"), ref.component("browser_tls"), ref.component("codex"), ref.component("react")]
}

ael.Component("node_builtins") {
    title = "Node built-in modules"
    statement = "The Node.js standard library, available only to Node-local runtimes, the server package and tooling."
    external = True
}
impl.Bind(ref.component("node_builtins")) { packages = ["node:assert", "node:assert/strict", "node:async_hooks", "node:buffer", "node:child_process", "node:cluster", "node:crypto", "node:dgram", "node:dns", "node:dns/promises", "node:events", "node:fs", "node:fs/promises", "node:http", "node:http2", "node:https", "node:inspector", "node:module", "node:net", "node:os", "node:path", "node:perf_hooks", "node:process", "node:querystring", "node:readline", "node:stream", "node:string_decoder", "node:timers", "node:timers/promises", "node:tls", "node:tty", "node:url", "node:util", "node:v8", "node:vm", "node:worker_threads", "node:zlib", "assert", "assert/strict", "async_hooks", "buffer", "child_process", "cluster", "crypto", "dgram", "dns", "dns/promises", "events", "fs", "fs/promises", "http", "http2", "https", "inspector", "module", "net", "os", "path", "perf_hooks", "process", "querystring", "readline", "stream", "string_decoder", "timers", "timers/promises", "tls", "tty", "url", "util", "v8", "vm", "worker_threads", "zlib"] }
