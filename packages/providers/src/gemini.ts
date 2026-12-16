import type { ByosProvider, CatalogModel } from '@byos/core';
import { friendlyModelName } from '@byos/core';
import { listModelsForEndpoint } from './catalog.js';
import { ProviderRequestError, sendProviderRequest, streamChatCompletions } from './chat.js';
import { endpointFor } from './endpoints.js';

/**
 * Gemini with the user's own Gemini API key (aistudio.google.com/apikey), straight from the browser or
 * a native app: chat through the Gemini API's OpenAI-compatible routes, images through its native
 * `generateContent`. Billed to the key's Google Cloud project, where a Google AI Pro or Ultra plan's
 * monthly Developer Program credits apply. A Google AI plan sign-in is not usable here: Google offers
 * none to third-party apps on Pro, and reusing Antigravity's sign-in outside its own CLI breaks
 * Antigravity's terms. TOKEN RULE: the key goes only to generativelanguage.googleapis.com.
 */
export const GEMINI_API_BASE_URL = 'https://generativelanguage.googleapis.com/v1beta';
/** Nano Banana 2, the Gemini API's current general image model (ai.google.dev, December 2026). */
export const GEMINI_DEFAULT_IMAGE_MODEL = 'gemini-3.1-flash-image';

const bare = (id: string) => id.replace(/^models\//, '');

export function gemini(): ByosProvider {
  return {
    id: 'gemini',
    displayName: 'Gemini',
    signIn: [{ kind: 'api-key', hint: 'A Gemini API key from aistudio.google.com/apikey' }],
    availability: () => ({ available: true }),
    listModels: async (token, signal): Promise<CatalogModel[]> =>
      (await listModelsForEndpoint(endpointFor('gemini', token), signal)).map(model => {
        const id = bare(model.id);
        return { id, name: model.name === friendlyModelName(model.id) ? friendlyModelName(id) : model.name };
      }),
    stream: (token, request) => streamChatCompletions(endpointFor('gemini', token), { ...request, model: bare(request.model) }),
  };
}

export type GeminiImageRequest = {
  prompt: string;
  /** 1 to 4; one call each. */
  n?: number;
  model?: string;
  /** Such as '1:1', '16:9' or '2:3'. The model's default (1:1) when omitted. */
  aspectRatio?: string;
  signal?: AbortSignal;
  fetch?: (input: string, init: RequestInit) => Promise<Response>;
};
export type GeminiImage = { mime: string; base64: string };

type Part = { text?: unknown; thought?: unknown; inlineData?: { mimeType?: unknown; data?: unknown }; inline_data?: { mime_type?: unknown; data?: unknown } };
const IMAGE_MIME = /^image\/(png|jpeg|webp|gif)$/;

/** The final image of one `generateContent` answer: the last image part that is not an interim thought. */
export function finalGeminiImage(payload: unknown): GeminiImage | undefined {
  const parts = (payload as { candidates?: Array<{ content?: { parts?: Part[] } }> })?.candidates?.[0]?.content?.parts;
  let found: GeminiImage | undefined;
  for (const part of Array.isArray(parts) ? parts : []) {
    if (part?.thought === true) continue;
    const mime = part.inlineData?.mimeType ?? part.inline_data?.mime_type;
    const data = part.inlineData?.data ?? part.inline_data?.data;
    if (typeof mime === 'string' && IMAGE_MIME.test(mime) && typeof data === 'string' && /^[A-Za-z0-9+/=]+$/.test(data)) found = { mime, base64: data };
  }
  return found;
}

/** Makes images with a Gemini image model (Nano Banana) on the key's project. */
export async function generateGeminiImages(apiKey: string, request: GeminiImageRequest): Promise<GeminiImage[]> {
  const n = request.n ?? 1;
  if (!request.prompt.trim()) throw new TypeError('A prompt is required.');
  if (!Number.isInteger(n) || n < 1 || n > 4) throw new TypeError('n must be 1 to 4.');
  const model = bare(request.model ?? GEMINI_DEFAULT_IMAGE_MODEL);
  if (!/^[a-z0-9][a-z0-9.-]{0,99}$/.test(model)) throw new TypeError('Invalid model.');
  if (request.aspectRatio !== undefined && !/^\d{1,2}:\d{1,2}$/.test(request.aspectRatio)) throw new TypeError('Invalid aspect ratio.');
  const send = request.fetch ?? ((input: string, init: RequestInit) => fetch(input, init));
  const body = JSON.stringify({
    contents: [{ parts: [{ text: request.prompt }] }],
    generationConfig: { responseModalities: ['IMAGE'], ...(request.aspectRatio ? { responseFormat: { image: { aspectRatio: request.aspectRatio } } } : {}) },
  });
  const images: GeminiImage[] = [];
  for (let i = 0; i < n; i++) {
    const response = await sendProviderRequest(() => send(`${GEMINI_API_BASE_URL}/models/${model}:generateContent`, {
      method: 'POST', signal: request.signal, redirect: 'error', credentials: 'omit',
      headers: { 'x-goog-api-key': apiKey, 'Content-Type': 'application/json' }, body,
    }), { provider: { name: 'Gemini', credential: 'api-key' }, signal: request.signal, secrets: [apiKey] });
    const image = finalGeminiImage(await response.json().catch(() => undefined));
    if (!image) throw new ProviderRequestError('Gemini answered without an image. Try a different prompt.', 502);
    images.push(image);
  }
  return images;
}
