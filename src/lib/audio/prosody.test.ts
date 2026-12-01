import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loudnessPerSecond, pitchTrack } from './prosody.ts';

const sr = 16000;
const tone = (hz: number, sec: number, amp = 0.1) => Float32Array.from({ length: sr * sec }, (_, i) => amp * Math.sin((2 * Math.PI * hz * i) / sr));

test('pitch of a 200 Hz tone is about 200 Hz', () => {
  const p = pitchTrack(tone(200, 1), sr);
  assert.ok(p.length > 10);
  const avg = p.reduce((s, x) => s + x, 0) / p.length;
  assert.ok(Math.abs(avg - 200) < 5, `got ${avg}`);
});

test('loudness of a 0.1-amplitude sine is about -23 dBFS; silence is skipped', () => {
  const s = new Float32Array(sr * 3);
  s.set(tone(200, 2), 0);
  const l = loudnessPerSecond(s, sr);
  assert.equal(l.length, 2);
  assert.ok(Math.abs(l[0] - -23) < 0.5, `got ${l[0]}`);
});
