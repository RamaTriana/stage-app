// Filler detection for mixed Indonesian–English speech.
// Same rules as the V1 test notebook (STAGE_V1_Test_v4.ipynb), so production scores match the reported test.

export type Word = { word: string; start: number; end: number; probability?: number };

/** Hesitation sounds: always a filler. */
const HES = new Set(['eh', 'ehm', 'em', 'emm', 'eee', 'ee', 'erm', 'um', 'uh', 'umm', 'hmm', 'hm', 'ah']);
const HES_RE = /^(e+h*m*|u+h*m*|h+m+|e+m+|a+h+)$/;
/** Two-word phrases that are always fillers. */
const ALWAYS2 = new Set(['apa namanya', 'gimana ya', 'apa ya', 'you know', 'i mean']);
const ALWAYS1 = new Set(['anu']);
/** Words that are fillers only at the start of a clause, after a pause (see PAUSE_SEC). */
const CONDITIONAL = new Set(['sebenarnya', 'basically', 'actually', 'jadi', 'kayak', 'terus', 'nah', 'gitu', 'okay', 'right', 'like', 'so']);
export const PAUSE_SEC = 0.3;

export function normalize(w: string): string {
  const t = w.toLowerCase().replace(/-/g, ' ').replace(/[^a-z0-9' ]/g, ' ').split(/\s+/).filter(Boolean);
  return t.map((x) => (x === 'oke' || x === 'ok' ? 'okay' : x)).join(' ');
}

export const isHesitation = (t: string) => HES.has(t) || HES_RE.test(t);

export type FillerHit = { text: string; kind: 'hesitation' | 'phrase' | 'conditional'; start: number; end: number };

/** Returns filler hits plus the content words (hesitations removed) used for WPM and conciseness. */
export function detectFillers(words: Word[]): { hits: FillerHit[]; contentWords: Word[] } {
  const toks = words.map((w) => ({ ...w, n: normalize(w.word) })).filter((w) => w.n);
  const hits: FillerHit[] = [];
  const contentWords: Word[] = [];
  for (let i = 0; i < toks.length; i++) {
    const t = toks[i];
    const next = toks[i + 1];
    if (next && ALWAYS2.has(`${t.n} ${next.n}`)) {
      hits.push({ text: `${t.n} ${next.n}`, kind: 'phrase', start: t.start, end: next.end });
      contentWords.push(t, next);
      i++;
      continue;
    }
    if (isHesitation(t.n)) {
      hits.push({ text: t.n, kind: 'hesitation', start: t.start, end: t.end });
      continue; // hesitations are not words
    }
    if (ALWAYS1.has(t.n)) {
      hits.push({ text: t.n, kind: 'phrase', start: t.start, end: t.end });
      contentWords.push(t);
      continue;
    }
    const gap = i > 0 ? t.start - toks[i - 1].end : Infinity;
    if (CONDITIONAL.has(t.n) && gap >= PAUSE_SEC) hits.push({ text: t.n, kind: 'conditional', start: t.start, end: t.end });
    contentWords.push(t);
  }
  return { hits, contentWords };
}
