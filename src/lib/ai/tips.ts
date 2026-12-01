// Coaching tips (KF-08). Gemini writes 3–5 short tips from the metrics only (no audio, no transcript text
// beyond the filler list). If Gemini is slow (> 8 s) or down, template tips are used instead.

import type { MetricResult } from '../metrics/metrics.ts';

export type Tip = { category: 'filler' | 'pace' | 'clarity' | 'energy' | 'confidence' | 'structure'; tip_text: string; at_second: number | null; source: 'gemini' | 'template' };
type Lang = 'id' | 'en';

const T = {
  id: {
    filler: (m: MetricResult) => `Ada ${m.fillerCount} filler (${m.fillerPerMin} per menit). Coba ganti “${m.fillers[0]?.text ?? 'eh'}” dengan jeda diam satu detik.`,
    paceFast: (m: MetricResult) => `Kecepatanmu ${m.wpm} kata per menit, sedikit terlalu cepat. Targetkan 110–160 dan beri jeda di akhir kalimat.`,
    paceSlow: (m: MetricResult) => `Kecepatanmu ${m.wpm} kata per menit. Coba sedikit lebih cepat (110–160) supaya pendengar tetap fokus.`,
    clarity: () => 'Beberapa kata kurang jelas. Buka mulut lebih lebar dan selesaikan akhir kata.',
    energy: () => 'Suaramu cenderung datar. Naikkan nada pada kata kunci dan turunkan di akhir kalimat.',
    confidence: () => 'Indikator penyampaianmu turun karena jeda panjang atau volume naik-turun. Latih kalimat pembuka sampai lancar.',
    structure: () => 'Pakai pola PREP: poin, alasan, contoh, poin lagi.',
  },
  en: {
    filler: (m: MetricResult) => `You used ${m.fillerCount} fillers (${m.fillerPerMin} per minute). Try a one-second silent pause instead of “${m.fillers[0]?.text ?? 'um'}”.`,
    paceFast: (m: MetricResult) => `You spoke at ${m.wpm} words per minute, a bit fast. Aim for 110–160 and pause at the end of each sentence.`,
    paceSlow: (m: MetricResult) => `You spoke at ${m.wpm} words per minute. Speed up a little (110–160) to keep listeners with you.`,
    clarity: () => 'Some words were unclear. Open your mouth a little more and finish word endings.',
    energy: () => 'Your voice sounded flat. Lift your pitch on key words and drop it at the end of sentences.',
    confidence: () => 'Your delivery indicator dropped because of long pauses or uneven volume. Rehearse your opening line until it flows.',
    structure: () => 'Use PREP: point, reason, example, point.',
  },
};

export function templateTips(m: MetricResult, lang: Lang): Tip[] {
  const t = T[lang];
  const s = m.scores;
  const ranked = (['filler', 'pace', 'clarity', 'energy', 'confidence'] as const).map((k) => [k, s[k]] as const).sort((a, b) => a[1] - b[1]);
  const tips: Tip[] = [];
  for (const [k, v] of ranked) {
    if (v >= 85 || tips.length >= 3) continue;
    const text = k === 'filler' ? t.filler(m) : k === 'pace' ? (m.wpm > 160 ? t.paceFast(m) : t.paceSlow(m)) : t[k]();
    tips.push({ category: k, tip_text: text, at_second: k === 'filler' ? m.fillers[0]?.start ?? null : null, source: 'template' });
  }
  if (tips.length < 3) tips.push({ category: 'structure', tip_text: t.structure(), at_second: null, source: 'template' });
  return tips;
}

export async function geminiTips(m: MetricResult, lang: Lang): Promise<Tip[]> {
  const model = process.env.GEMINI_MODEL ?? 'gemini-3.8-flash';
  const prompt = `You are a public speaking coach for university students. Write 3 to 5 short, specific tips in ${lang === 'id' ? 'Indonesian' : 'English'} based only on these measurements. Do not invent numbers or change the scores.
Measurements: ${JSON.stringify({ wpm: m.wpm, fillerPerMin: m.fillerPerMin, fillers: m.fillers.slice(0, 8).map((f) => ({ text: f.text, at: f.start })), pauseRatio: m.pauseRatio, scores: m.scores })}
Answer as JSON: [{"category":"filler|pace|clarity|energy|confidence|structure","tip_text":"...","at_second":number|null}]`;
  const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${process.env.GEMINI_API_KEY}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], generationConfig: { responseMimeType: 'application/json', temperature: 0.4 } }),
    signal: AbortSignal.timeout(8_000),
  });
  if (!res.ok) throw new Error(`gemini ${res.status}`);
  const j = await res.json();
  const text = j?.candidates?.[0]?.content?.parts?.[0]?.text ?? '[]';
  const arr = JSON.parse(text) as Omit<Tip, 'source'>[];
  const cats = new Set(['filler', 'pace', 'clarity', 'energy', 'confidence', 'structure']);
  const tips = arr.filter((x) => cats.has(x.category) && typeof x.tip_text === 'string').slice(0, 5).map((x) => ({ ...x, source: 'gemini' as const }));
  if (tips.length < 3) throw new Error('gemini returned too few tips');
  return tips;
}

export async function coachingTips(m: MetricResult, lang: Lang): Promise<Tip[]> {
  try {
    return await geminiTips(m, lang);
  } catch {
    return templateTips(m, lang);
  }
}
