import { requireStoragePrefix, resolveStorage, safeGet, safeRemove, safeSet, type ByosStorage } from './storage.js';

/**
 * Picking one sign-in method when a provider offers several ways to reach the same subscription
 * (ChatGPT: the Codex device-code sign-in or OpenAI's official Sign in with ChatGPT). Either can be
 * withdrawn by the provider, so the person keeps both and picks under Advanced; the panel then shows
 * only the picked one. Keys are stable strings the host names, so the store outlives a reordering.
 */
export type SignInChoiceOption = {
  /** Stable key, also what the store saves: `[a-z0-9][a-z0-9_-]{0,63}`. */
  key: string;
  /** Short name for the menu ("Code (Codex)"). */
  label: string;
  /** One sentence under the menu while this option is picked. */
  detail?: string;
};

const KEY = /^[a-z0-9][a-z0-9_-]{0,63}$/;

/** Throws on an empty list, a malformed or duplicate key, or an empty label. */
export function assertSignInChoiceOptions(options: readonly SignInChoiceOption[]): void {
  if (!Array.isArray(options) || options.length === 0) throw new TypeError('Sign-in choice needs at least one option.');
  const seen = new Set<string>();
  for (const option of options) {
    if (!option || typeof option.key !== 'string' || !KEY.test(option.key)) throw new TypeError('Sign-in choice keys must match [a-z0-9][a-z0-9_-]{0,63}.');
    if (seen.has(option.key)) throw new TypeError(`Duplicate sign-in choice key: ${option.key}`);
    if (typeof option.label !== 'string' || !option.label.trim()) throw new TypeError('Sign-in choice labels must not be empty.');
    seen.add(option.key);
  }
}

/** `saved` when it names an option, else the first option's key (the default). */
export function resolveSignInChoice(options: readonly SignInChoiceOption[], saved: string | null | undefined): string {
  assertSignInChoiceOptions(options);
  return options.some(option => option.key === saved) ? saved as string : options[0]!.key;
}

export type SignInChoiceStore = {
  /** The picked key for `providerId`, or the first option's when nothing valid is saved. */
  read: (providerId: string, options: readonly SignInChoiceOption[]) => string;
  /** Saves `key`; an unknown key is refused. Picking the default clears the saved value. */
  write: (providerId: string, options: readonly SignInChoiceOption[], key: string) => void;
  clear: (providerId: string) => void;
};

/** A per-provider pick, kept in local storage under `prefix + providerId`. Never holds a credential. */
export function createSignInChoiceStore(options: { prefix: string; storage?: ByosStorage }): SignInChoiceStore {
  const prefix = requireStoragePrefix(options.prefix);
  const storage = () => resolveStorage(options.storage).local;
  return {
    read: (providerId, choices) => resolveSignInChoice(choices, safeGet(storage(), prefix + providerId)),
    write: (providerId, choices, key) => {
      assertSignInChoiceOptions(choices);
      if (!choices.some(option => option.key === key)) throw new TypeError(`Unknown sign-in choice: ${key}`);
      if (key === choices[0]!.key) safeRemove(storage(), prefix + providerId);
      else safeSet(storage(), prefix + providerId, key);
    },
    clear: providerId => safeRemove(storage(), prefix + providerId),
  };
}
