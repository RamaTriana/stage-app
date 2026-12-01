// Speech-to-text with word timestamps (server only).
// Uses the OpenAI-compatible /audio/transcriptions endpoint, so the provider is a setting:
//   - OpenAI:  WHISPER_BASE_URL=https://api.openai.com/v1      WHISPER_MODEL=whisper-1
//   - Groq:    WHISPER_BASE_URL=https://api.groq.com/openai/v1 WHISPER_MODEL=whisper-large-v3  (same model as our V1 test)
// V1 (28–30 Nov) was run with open-source Whisper large-v3 + the filler prompt below. Re-run V1 after switching provider.

import type { Word } from '../metrics/fillers.ts';

export const FILLER_PROMPT = 'Umm, eh, ehm, so, like, you know, jadi, kayak, apa ya, terus, nah.';

export type Transcript = { text: string; language: string | null; words: Word[]; durationSec: number };

type VerboseJson = {
  text: string;
  language?: string;
  duration?: number;
  words?: { word: string; start: number; end: number }[];
  segments?: { start: number; end: number; avg_logprob?: number }[];
};

/** language: 'id' | 'en' when the user picked one; 'mix' or undefined lets Whisper detect it (config B in V1). */
export async function transcribe(audio: Blob, opts: { language?: 'id' | 'en' | 'mix'; filename?: string } = {}): Promise<Transcript> {
  const base = process.env.WHISPER_BASE_URL ?? 'https://api.openai.com/v1';
  const form = new FormData();
  form.append('file', audio, opts.filename ?? 'take.webm');
  form.append('model', process.env.WHISPER_MODEL ?? 'whisper-1');
  form.append('response_format', 'verbose_json');
  form.append('timestamp_granularities[]', 'word');
  form.append('timestamp_granularities[]', 'segment');
  form.append('temperature', '0');
  form.append('prompt', FILLER_PROMPT);
  if (opts.language === 'id' || opts.language === 'en') form.append('language', opts.language);

  const res = await fetch(`${base}/audio/transcriptions`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${process.env.WHISPER_API_KEY}` },
    body: form,
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) throw new Error(`whisper ${res.status}: ${(await res.text()).slice(0, 200)}`);
  const j = (await res.json()) as VerboseJson;

  // Hosted APIs give no per-word probability; use the segment's average log-probability for clarity.
  const segs = j.segments ?? [];
  const probAt = (t: number) => {
    const s = segs.find((x) => t >= x.start && t <= x.end);
    return s?.avg_logprob !== undefined ? Math.exp(s.avg_logprob) : undefined;
  };
  const words: Word[] = (j.words ?? []).map((w) => ({ word: w.word, start: w.start, end: w.end, probability: probAt(w.start) }));
  return { text: j.text, language: j.language ?? null, words, durationSec: j.duration ?? (words.at(-1)?.end ?? 0) };
}
