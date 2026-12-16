import assert from 'node:assert/strict';
import test from 'node:test';
// Built output: sources use NodeNext `.js` imports.
import { gemini, generateGeminiImages, finalGeminiImage, GEMINI_DEFAULT_IMAGE_MODEL } from '../dist/index.js';

// Synthetic key and answers only.
const KEY = 'AIza-synthetic-key';
type Call = { url: string; init?: RequestInit };
function fakeFetch(respond: (call: Call) => Response): Call[] {
  const calls: Call[] = [];
  globalThis.fetch = (async (url: string | URL, init?: RequestInit) => { const call = { url: String(url), init }; calls.push(call); return respond(call); }) as typeof fetch;
  return calls;
}
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

test('Gemini lists chat models from the key, without the models/ prefix or image models', async () => {
  const calls = fakeFetch(() => json({ data: [{ id: 'models/gemini-4-argon' }, { id: 'models/gemini-3.1-flash-image' }, { id: 'models/text-embedding-005' }] }));
  const provider = gemini();
  assert.equal(provider.id, 'gemini');
  assert.deepEqual(provider.signIn, [{ kind: 'api-key', hint: 'A Gemini API key from aistudio.google.com/apikey' }]);
  const models = await provider.listModels(KEY);
  assert.deepEqual(models.map(m => m.id), ['gemini-4-argon']);
  assert.equal(calls[0]!.url, 'https://generativelanguage.googleapis.com/v1beta/openai/models');
  assert.equal((calls[0]!.init!.headers as Record<string, string>).Authorization, `Bearer ${KEY}`);
});

test('an image comes from generateContent, the final non-thought image part, with the key only in its header', async () => {
  const calls = fakeFetch(() => json({ candidates: [{ content: { parts: [
    { text: 'here you go' },
    { thought: true, inlineData: { mimeType: 'image/png', data: 'dGhvdWdodA==' } },
    { inlineData: { mimeType: 'image/png', data: 'ZmluYWw=' } },
  ] } }] }));
  const images = await generateGeminiImages(KEY, { prompt: 'a small owl', n: 2, aspectRatio: '1:1' });
  assert.deepEqual(images, [{ mime: 'image/png', base64: 'ZmluYWw=' }, { mime: 'image/png', base64: 'ZmluYWw=' }]);
  assert.equal(calls.length, 2);
  assert.equal(calls[0]!.url, `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_DEFAULT_IMAGE_MODEL}:generateContent`);
  assert.ok(!calls[0]!.url.includes(KEY));
  assert.equal((calls[0]!.init!.headers as Record<string, string>)['x-goog-api-key'], KEY);
  const body = JSON.parse(String(calls[0]!.init!.body));
  assert.deepEqual(body.generationConfig.responseModalities, ['IMAGE']);
  assert.equal(body.contents[0].parts[0].text, 'a small owl');
});

test('a refusal never repeats the key, and an answer with no image says so', async () => {
  fakeFetch(() => json({ error: { message: `API key ${KEY} not valid` } }, 400));
  await assert.rejects(generateGeminiImages(KEY, { prompt: 'owl' }), (e: Error) => !e.message.includes(KEY));
  fakeFetch(() => json({ candidates: [{ content: { parts: [{ text: 'I cannot draw that' }] } }] }));
  await assert.rejects(generateGeminiImages(KEY, { prompt: 'owl' }), /without an image/);
  assert.equal(finalGeminiImage({ candidates: [{ content: { parts: [{ inline_data: { mime_type: 'image/webp', data: 'AAAA' } }] } }] })?.mime, 'image/webp');
  assert.equal(finalGeminiImage({ candidates: [{ content: { parts: [{ inlineData: { mimeType: 'text/html', data: 'AAAA' } }] } }] }), undefined);
  await assert.rejects(generateGeminiImages(KEY, { prompt: 'owl', model: '../evil' }), TypeError);
});
