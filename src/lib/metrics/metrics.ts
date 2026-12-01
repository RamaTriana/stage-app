// Rule-based metric engine (proposal Table 5, SRS Tabel 9 / KF-07).
// Same input -> same score. No model decides the score; Gemini only writes tips from these numbers.

import { detectFillers, normalize, type FillerHit, type Word } from './fillers.ts';

/** Prosody computed on the phone after recording (see src/lib/audio/prosody.ts). */
export type Prosody = {
  /** loudness per second in dBFS (negative numbers, e.g. -24) */
  loudnessDb: number[];
  /** pitch per voiced frame in Hz (unvoiced frames left out) */
  pitchHz: number[];
};

export type MetricInput = { words: Word[]; durationSec: number; prosody?: Prosody; transcript?: string };

export type MetricResult = {
  wpm: number;
  fillerCount: number;
  fillerPerMin: number;
  pauseRatio: number;
  scores: { pace: number; filler: number; clarity: number; energy: number; confidence: number; volume: number; conciseness: number };
  /** the four parts of the confidence indicator, always shown to the user */
  confidenceParts: { filler: number; pause: number; volume: number; pitchStability: number };
  overall: number;
  fillers: FillerHit[];
};

export const WEIGHTS = { pace: 0.2, filler: 0.2, clarity: 0.15, energy: 0.15, confidence: 0.15, volume: 0.05, conciseness: 0.1 } as const;
const LONG_PAUSE = 2; // seconds; not counted as speaking time
const clamp = (x: number, lo = 0, hi = 100) => Math.max(lo, Math.min(hi, x));
const round = (x: number, d = 1) => Math.round(x * 10 ** d) / 10 ** d;
const mean = (a: number[]) => (a.length ? a.reduce((s, x) => s + x, 0) / a.length : 0);
const sd = (a: number[]) => {
  if (a.length < 2) return 0;
  const m = mean(a);
  return Math.sqrt(a.reduce((s, x) => s + (x - m) ** 2, 0) / (a.length - 1));
};
const semitones = (hz: number) => 12 * Math.log2(hz / 55);

/** Pace: full score 110–160 words per speaking minute, minus 2 per word/min outside. */
export function paceScore(wpm: number) {
  const dist = wpm < 110 ? 110 - wpm : wpm > 160 ? wpm - 160 : 0;
  return clamp(100 - 2 * dist);
}
/** Filler: max(0, 100 − 8 × fillers per minute). */
export const fillerScore = (fpm: number) => clamp(100 - 8 * fpm);
/** Pause: ratio of silence ≤ 0.10 is ideal. */
export const pauseScore = (ratio: number) => (ratio <= 0.1 ? 100 : clamp(100 - 200 * (ratio - 0.1)));

export function clarityScore(words: Word[]) {
  const p = words.map((w) => w.probability).filter((x): x is number => typeof x === 'number');
  if (!p.length) return 70; // hosted API without word probabilities: neutral value, flagged in the UI
  return clamp(mean(p) * 100 - 2 * p.filter((x) => x < 0.5).length);
}

/** Volume consistency: 100 × (1 − variation of loudness per second). */
export function volumeScore(loudnessDb: number[]) {
  if (loudnessDb.length < 2) return 70;
  const amp = loudnessDb.map((db) => 10 ** (db / 20));
  const cv = sd(amp) / (mean(amp) || 1);
  return clamp(100 * (1 - cv));
}

/** Energy: pitch variation (ideal 2–6 semitones) combined with mean loudness (ideal −30…−12 dBFS). */
export function energyScore(pr?: Prosody) {
  if (!pr || pr.pitchHz.length < 5) return 70;
  const v = sd(pr.pitchHz.map(semitones));
  const pitchPart = v >= 2 && v <= 6 ? 100 : clamp(100 - 20 * (v < 2 ? 2 - v : v - 6));
  const L = mean(pr.loudnessDb);
  const loudPart = L >= -30 && L <= -12 ? 100 : clamp(100 - 4 * (L < -30 ? -30 - L : L + 12));
  return clamp(0.6 * pitchPart + 0.4 * loudPart);
}

/** Pitch stability: share of frame-to-frame jumps larger than 3 semitones (voice breaks, wobble). */
export function pitchStability(pitchHz: number[]) {
  if (pitchHz.length < 5) return 70;
  const st = pitchHz.map(semitones);
  let jumps = 0;
  for (let i = 1; i < st.length; i++) if (Math.abs(st[i] - st[i - 1]) > 3) jumps++;
  return clamp(100 * (1 - (2 * jumps) / (st.length - 1)));
}

/** Conciseness: 100 minus 5 per repeated three-word phrase and 5 per sentence over 25 words. */
export function concisenessScore(contentWords: string[], transcript?: string) {
  const seen = new Map<string, number>();
  for (let i = 0; i + 2 < contentWords.length; i++) {
    const k = contentWords.slice(i, i + 3).join(' ');
    seen.set(k, (seen.get(k) ?? 0) + 1);
  }
  const repeats = [...seen.values()].filter((n) => n > 1).length;
  const sentences = (transcript ?? '').split(/[.!?]+/).map((s) => s.trim().split(/\s+/).filter(Boolean).length);
  const long = sentences.filter((n) => n > 25).length;
  return clamp(100 - 5 * repeats - 5 * long);
}

export function computeMetrics({ words, durationSec, prosody, transcript }: MetricInput): MetricResult {
  const { hits, contentWords } = detectFillers(words);
  const tokens = contentWords.flatMap((w) => normalize(w.word).split(' ').filter(Boolean));

  // silence between words; gaps over 2 s are removed from speaking time
  let silence = 0;
  let longPauses = 0;
  for (let i = 1; i < words.length; i++) {
    const gap = Math.max(0, words[i].start - words[i - 1].end);
    if (gap > LONG_PAUSE) longPauses += gap;
    else silence += gap;
  }
  const speakingSec = Math.max(1, durationSec - longPauses);
  const wpm = (tokens.length / speakingSec) * 60;
  const fillerPerMin = (hits.length / Math.max(durationSec, 1)) * 60;
  const pauseRatio = (silence + longPauses) / Math.max(durationSec, 1);

  const parts = {
    filler: fillerScore(fillerPerMin),
    pause: pauseScore(pauseRatio),
    volume: volumeScore(prosody?.loudnessDb ?? []),
    pitchStability: pitchStability(prosody?.pitchHz ?? []),
  };
  const confidence = 0.35 * parts.filler + 0.25 * parts.pause + 0.2 * parts.volume + 0.2 * parts.pitchStability;
  const scores = {
    pace: paceScore(wpm),
    filler: parts.filler,
    clarity: clarityScore(words),
    energy: energyScore(prosody),
    confidence,
    volume: parts.volume,
    conciseness: concisenessScore(tokens, transcript),
  };
  const overall = (Object.keys(WEIGHTS) as (keyof typeof WEIGHTS)[]).reduce((s, k) => s + WEIGHTS[k] * scores[k], 0);
  const r = (o: Record<string, number>) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, round(v)]));
  return {
    wpm: round(wpm),
    fillerCount: hits.length,
    fillerPerMin: round(fillerPerMin, 2),
    pauseRatio: round(pauseRatio, 3),
    scores: r(scores) as MetricResult['scores'],
    confidenceParts: r(parts) as MetricResult['confidenceParts'],
    overall: round(overall),
    fillers: hits,
  };
}

/** BR-01: starting level from the baseline score. */
export const levelFromBaseline = (score: number) => (score < 50 ? 'pemula' : score < 75 ? 'menengah' : 'mahir');
