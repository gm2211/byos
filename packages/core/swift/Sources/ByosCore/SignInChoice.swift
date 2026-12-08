import Foundation

/// Picking one sign-in method when a provider offers several ways to the same subscription; the
/// Swift side of `@byos/core` `sign-in-choice.ts`. Either way can be withdrawn by the provider, so
/// the person keeps both and picks under Advanced (Giulio, 2026-12-08).
public struct SignInChoiceOption: Equatable, Hashable, Sendable, Identifiable {
    /// Stable key, also what the store saves: `[a-z0-9][a-z0-9_-]{0,63}`.
    public var key: String
    public var label: String
    public var detail: String?
    public var id: String { key }

    public init(key: String, label: String, detail: String? = nil) {
        self.key = key
        self.label = label
        self.detail = detail
    }

    /// `saved` when it names one of `options`, else the first option's key (the default).
    public static func resolve(_ options: [SignInChoiceOption], saved: String?) -> String? {
        if let saved, options.contains(where: { $0.key == saved }) { return saved }
        return options.first?.key
    }
}

/// A per-provider pick in `UserDefaults` under `prefix + providerID`. Never holds a credential.
/// Picking the default clears the saved value, like the TypeScript store.
public struct SignInChoiceStore: @unchecked Sendable {
    public let prefix: String
    let defaults: UserDefaults

    public init(prefix: String, defaults: UserDefaults = .standard) {
        self.prefix = prefix
        self.defaults = defaults
    }

    public func key(for providerID: String) -> String { prefix + providerID }

    public func read(_ providerID: String, options: [SignInChoiceOption]) -> String? {
        SignInChoiceOption.resolve(options, saved: defaults.string(forKey: key(for: providerID)))
    }

    public func write(_ providerID: String, options: [SignInChoiceOption], key picked: String) {
        guard options.contains(where: { $0.key == picked }) else { return }
        if picked == options.first?.key { defaults.removeObject(forKey: key(for: providerID)) }
        else { defaults.set(picked, forKey: key(for: providerID)) }
    }
}

/// ChatGPT's two ways in: the Codex code sign-in (`CodexSignIn`, the default) and OpenAI's official
/// Sign in with ChatGPT (`ChatGPTSignIn`). Same keys, labels and order as `@byos/codex`
/// `CHATGPT_SIGN_IN_CHOICES`.
public enum ChatGPTSignInChoices {
    public static let code = SignInChoiceOption(key: "code", label: "Code (Codex)", detail: "Enter a code on ChatGPT's page, as the Codex app does. Works on most Plus and Pro plans.")
    public static let official = SignInChoiceOption(key: "official", label: "OpenAI app sign-in", detail: "OpenAI's Sign in with ChatGPT for apps. Some ChatGPT workspaces and plans don't allow it.")
    public static let all: [SignInChoiceOption] = [code, official]
}
