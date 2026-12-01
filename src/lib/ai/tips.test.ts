import { test } from 'node:test';
import assert from 'node:assert/strict';
import { computeMetrics } from '../metrics/metrics.ts';
import { coachingTips, templateTips } from './tips.ts';

const words = Array.from({ length: 170 }, (_, i) => ({ word: i % 9 === 0 ? 'ehm' : `kata${i}`, start: i * 0.33, end: i * 0.33 + 0.25, probability: 0.85 }));
const m = computeMetrics({ words, durationSec: 60 });

test('template tips: 3 tips, worst metrics first, in the right language', () => {
  const id = templateTips(m, 'id');
  assert.ok(id.length >= 3 && id.length <= 5);
  assert.equal(id[0].category, 'filler');
  assert.match(id[0].tip_text, /filler/);
  assert.match(templateTips(m, 'en')[0].tip_text, /fillers/);
});

test('falls back to templates when Gemini is unreachable', async () => {
  const real = globalThis.fetch;
  globalThis.fetch = (async () => { throw new Error('offline'); }) as typeof fetch;
  try {
    const tips = await coachingTips(m, 'id');
    assert.ok(tips.every((t) => t.source === 'template'));
  } finally { globalThis.fetch = real; }
});
