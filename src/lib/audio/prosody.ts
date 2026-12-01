// Runs in the browser after recording (KF-06): loudness per second and pitch per frame.
// Only these numbers are sent with the take; the analysis server never needs to decode audio for them.

import type { Prosody } from '../metrics/metrics.ts';

/** Loudness per second in dBFS. */
export function loudnessPerSecond(samples: Float32Array, sampleRate: number): number[] {
  const out: number[] = [];
  for (let s = 0; s + sampleRate <= samples.length; s += sampleRate) {
    let sum = 0;
    for (let i = s; i < s + sampleRate; i++) sum += samples[i] * samples[i];
    const rms = Math.sqrt(sum / sampleRate);
    if (rms > 1e-4) out.push(Math.round(20 * Math.log10(rms) * 10) / 10); // skip silent seconds
  }
  return out;
}

/** Pitch per 40 ms frame with autocorrelation; unvoiced or silent frames are skipped. Range 70–400 Hz. */
export function pitchTrack(samples: Float32Array, sampleRate: number, frameSec = 0.04): number[] {
  const n = Math.floor(frameSec * sampleRate);
  const minLag = Math.floor(sampleRate / 400), maxLag = Math.floor(sampleRate / 70);
  const out: number[] = [];
  for (let s = 0; s + n + maxLag < samples.length; s += n) {
    let energy = 0;
    for (let i = 0; i < n; i++) energy += samples[s + i] ** 2;
    if (energy / n < 1e-4) continue;
    let best = 0, bestLag = 0;
    for (let lag = minLag; lag <= maxLag; lag++) {
      let c = 0;
      for (let i = 0; i < n; i++) c += samples[s + i] * samples[s + i + lag];
      if (c > best) { best = c; bestLag = lag; }
    }
    if (bestLag && best / energy > 0.5) out.push(Math.round((sampleRate / bestLag) * 10) / 10);
  }
  return out;
}

export function computeProsody(samples: Float32Array, sampleRate: number): Prosody {
  return { loudnessDb: loudnessPerSecond(samples, sampleRate), pitchHz: pitchTrack(samples, sampleRate) };
}

/** Browser helper: decode a recorded Blob and compute prosody (mono, first channel). */
export async function prosodyFromBlob(blob: Blob): Promise<Prosody> {
  const ctx = new AudioContext();
  try {
    const buf = await ctx.decodeAudioData(await blob.arrayBuffer());
    return computeProsody(buf.getChannelData(0), buf.sampleRate);
  } finally {
    await ctx.close();
  }
}
