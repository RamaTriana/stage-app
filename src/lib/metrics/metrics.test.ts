import { test } from 'node:test';
import assert from 'node:assert/strict';
import { detectFillers, normalize } from './fillers.ts';
import { computeMetrics, paceScore, fillerScore, pauseScore, levelFromBaseline, WEIGHTS } from './metrics.ts';
import { campusReadyScore, matchScore, isRecommended, reviewEarnsPoints, nextStreak, MATCH_THRESHOLD } from '../rules.ts';

const w = (word: string, start: number, end: number, probability = 0.9) => ({ word, start, end, probability });

test('normalize: case, punctuation, hyphen, oke -> okay', () => {
  assert.equal(normalize('Teman-teman,'), 'teman teman');
  assert.equal(normalize('Oke.'), 'okay');
});

test('fillers: hesitations, phrases, and pause rule for ambiguous words', () => {
  const words = [w('Em', 0, 0.3), w('selamat', 0.4, 0.7), w('pagi.', 0.7, 1), w('Jadi', 1.5, 1.7), w('saya', 1.7, 1.9),
    w('jadi', 2.0, 2.2), w('lebih', 2.2, 2.4), w('cepat,', 2.4, 2.7), w('you', 3.2, 3.3), w('know,', 3.3, 3.5), w('apa', 4.0, 4.1), w('ya', 4.1, 4.2)];
  const { hits, contentWords } = detectFillers(words);
  assert.deepEqual(hits.map((h) => h.text), ['em', 'jadi', 'you know', 'apa ya']);
  // the second "jadi" (meaning "becomes", no pause before it) is not a filler
  assert.equal(hits.filter((h) => h.text === 'jadi').length, 1);
  // hesitation sounds are not counted as words
  assert.ok(!contentWords.some((x) => normalize(x.word) === 'em'));
});

test('score formulas match proposal Table 5', () => {
  assert.equal(paceScore(130), 100);
  assert.equal(paceScore(100), 80);
  assert.equal(paceScore(175), 70);
  assert.equal(fillerScore(3), 76);
  assert.equal(pauseScore(0.08), 100);
  assert.equal(pauseScore(0.2), 80);
  assert.equal(Object.values(WEIGHTS).reduce((s, x) => s + x, 0).toFixed(2), '1.00');
});

test('computeMetrics: same input gives same output, scores within 0–100', () => {
  const words = Array.from({ length: 140 }, (_, i) => w(i % 20 === 0 ? 'eh' : `kata${i % 37}`, i * 0.42, i * 0.42 + 0.3));
  const prosody = { loudnessDb: Array.from({ length: 60 }, (_, i) => -22 + (i % 3)), pitchHz: Array.from({ length: 200 }, (_, i) => 180 + 30 * Math.sin(i / 10)) };
  const a = computeMetrics({ words, durationSec: 60, prosody, transcript: 'Kalimat pendek. Kalimat kedua.' });
  const b = computeMetrics({ words, durationSec: 60, prosody, transcript: 'Kalimat pendek. Kalimat kedua.' });
  assert.deepEqual(a, b);
  assert.equal(a.fillerCount, 7);
  for (const v of Object.values(a.scores)) assert.ok(v >= 0 && v <= 100);
  assert.ok(a.overall > 0 && a.overall <= 100);
  assert.ok(a.wpm > 120 && a.wpm < 140, `wpm ${a.wpm}`);
});

test('long pauses do not lower WPM', () => {
  const words = [...Array.from({ length: 60 }, (_, i) => w(`a${i}`, i * 0.4, i * 0.4 + 0.3)), ...Array.from({ length: 60 }, (_, i) => w(`b${i}`, 34 + i * 0.4, 34 + i * 0.4 + 0.3))];
  const m = computeMetrics({ words, durationSec: 58 });
  assert.ok(m.wpm > 140, `wpm ${m.wpm}`);
});

test('BR-01 levels', () => {
  assert.equal(levelFromBaseline(49.9), 'pemula');
  assert.equal(levelFromBaseline(50), 'menengah');
  assert.equal(levelFromBaseline(75), 'mahir');
});

test('Campus-Ready Score weights', () => {
  assert.equal(campusReadyScore({ lastScores: [80, 80, 80, 80, 80, 0], modulesCompleted: 3, modulesTotal: 6, peerRatings: [5], activeDaysLast30: 15 }), 75);
});

test('match score and threshold', () => {
  const day = 3600 * 1000;
  const s = matchScore({ topic: 'pitching startup', level: 'menengah', slot: [0, 2 * day] }, { topic: 'pitching startup', level: 'menengah', slot: [day, 3 * day] });
  assert.equal(s, 0.85);
  assert.ok(s >= MATCH_THRESHOLD);
  const far = matchScore({ topic: 'MC', level: 'pemula', slot: [0, day] }, { topic: 'sidang skripsi', level: 'mahir', slot: [2 * day, 3 * day] });
  assert.ok(far < MATCH_THRESHOLD);
});

test('Recommended label and anti-gaming rule', () => {
  assert.equal(isRecommended({ level: 'menengah', campusReady: 70 }, { minLevel: 'menengah', minCampusScore: 60 }), true);
  assert.equal(isRecommended({ level: 'pemula', campusReady: 90 }, { minLevel: 'menengah', minCampusScore: null }), false);
  assert.equal(reviewEarnsPoints({ secondsSpent: 20, scores: [4, 3, 5, 4, 4] }), false);
  assert.equal(reviewEarnsPoints({ secondsSpent: 90, scores: [4, 4, 4, 4, 4] }), false);
  assert.equal(reviewEarnsPoints({ secondsSpent: 90, scores: [4, 3, 5, 4, 4] }), true);
});

test('streak', () => {
  assert.equal(nextStreak('2026-12-01', '2026-12-02', 4), 5);
  assert.equal(nextStreak('2026-12-01', '2026-12-01', 4), 4);
  assert.equal(nextStreak('2026-11-28', '2026-12-02', 4), 1);
});
