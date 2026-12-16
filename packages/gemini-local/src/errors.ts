export type GeminiErrorCode = 'storage-unavailable' | 'not-installed' | 'auth-failed' | 'not-eligible' | 'reconnect-required' | 'unavailable' | 'no-image' | 'timeout' | 'canceled' | 'busy';
const messages: Record<GeminiErrorCode, string> = {
  'storage-unavailable': 'The Gemini sign-in could not be read or saved in protected storage.',
  'not-installed': 'Google\'s Antigravity CLI (agy) is not installed for this user.',
  'auth-failed': 'Google refused the sign-in. Start again and paste the newest code.',
  'not-eligible': 'Google says this account is not eligible yet. Verify it at accounts.google.com, or sign in with the account that has the Google AI plan.',
  'reconnect-required': 'Sign in with Google again.',
  unavailable: 'Gemini is temporarily unavailable. Try again later.',
  'no-image': 'Gemini finished without making an image.',
  timeout: 'Gemini did not answer in time.',
  canceled: 'Gemini request canceled.',
  busy: 'Another Gemini sign-in is in progress. Finish or cancel it first.',
};
/** Fixed text only; never anything Google or agy said, which could carry a token. */
export class GeminiError extends Error {
  readonly code: GeminiErrorCode;
  constructor(code: GeminiErrorCode, options?: { cause?: unknown }) { super(messages[code], options); this.name = 'GeminiError'; this.code = code; }
}
export function checkSignal(signal?: AbortSignal): void { if (signal?.aborted) throw new GeminiError('canceled'); }
