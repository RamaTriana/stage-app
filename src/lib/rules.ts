// Business rules from the SRS (BR-01…BR-12) that the server needs in M4–M5.

export type Level = 'pemula' | 'menengah' | 'mahir';
const LEVELS: Level[] = ['pemula', 'menengah', 'mahir'];

/** Campus-Ready Score: last five scores 50%, path completion 20%, peer ratings 20%, active days 10%. */
export function campusReadyScore(input: {
  lastScores: number[]; // newest first, 0–100
  modulesCompleted: number;
  modulesTotal: number;
  peerRatings: number[]; // 1–5 averages of received reviews
  activeDaysLast30: number;
}) {
  const last5 = input.lastScores.slice(0, 5);
  const avg = (a: number[]) => (a.length ? a.reduce((s, x) => s + x, 0) / a.length : 0);
  const path = input.modulesTotal ? (100 * input.modulesCompleted) / input.modulesTotal : 0;
  const peer = input.peerRatings.length ? ((avg(input.peerRatings) - 1) / 4) * 100 : 0;
  const active = Math.min(30, input.activeDaysLast30) / 30 * 100;
  return Math.round((0.5 * avg(last5) + 0.2 * path + 0.2 * peer + 0.1 * active) * 10) / 10;
}

/** Peer match: topic 40%, level gap 30%, schedule overlap 30%. A partner is suggested from 0.6. */
export function matchScore(a: { topic: string; level: Level; slot: [number, number] }, b: { topic: string; level: Level; slot: [number, number] }) {
  const words = (s: string) => new Set(s.toLowerCase().split(/\W+/).filter((w) => w.length > 2));
  const ta = words(a.topic), tb = words(b.topic);
  const inter = [...ta].filter((w) => tb.has(w)).length;
  const topic = a.topic.trim().toLowerCase() === b.topic.trim().toLowerCase() ? 1 : inter / Math.max(1, Math.min(ta.size, tb.size));
  const gap = Math.abs(LEVELS.indexOf(a.level) - LEVELS.indexOf(b.level));
  const level = gap === 0 ? 1 : gap === 1 ? 0.5 : 0;
  const overlap = Math.max(0, Math.min(a.slot[1], b.slot[1]) - Math.max(a.slot[0], b.slot[0]));
  const shorter = Math.max(1, Math.min(a.slot[1] - a.slot[0], b.slot[1] - b.slot[0]));
  const schedule = Math.min(1, overlap / shorter);
  return Math.round((0.4 * topic + 0.3 * level + 0.3 * schedule) * 1000) / 1000;
}
export const MATCH_THRESHOLD = 0.6;

/** "Recommended" label for an opportunity (BR-06). */
export function isRecommended(user: { level: Level; campusReady: number }, opp: { minLevel: Level | null; minCampusScore: number | null }) {
  const levelOk = !opp.minLevel || LEVELS.indexOf(user.level) >= LEVELS.indexOf(opp.minLevel);
  return levelOk && user.campusReady >= (opp.minCampusScore ?? 0);
}

/** A module is passed when the best drill score reaches the module threshold (default 65). */
export const modulePassed = (bestScore: number, minPass = 65) => bestScore >= minPass;

/** Reviewer points: 10 per submitted review; kept apart from the Campus-Ready Score (BR-05/BR-12). */
export const reviewerPoints = (submittedReviews: number) => 10 * submittedReviews;

/** Anti-gaming: a review sent in under 30 s or with five identical scores earns no points. */
export function reviewEarnsPoints(r: { secondsSpent: number; scores: number[] }) {
  return r.secondsSpent >= 30 && new Set(r.scores).size > 1;
}

/** Daily limits (BR-10, coach rule). */
export const LIMITS = { analysesPerDay: 30, coachSessionsPerDay: 3, coachMinutes: 15, minSpeechSec: 20 } as const;

/** Streak: +1 when practicing the day after the last practice, reset after a missed day. */
export function nextStreak(lastPracticeDate: string | null, today: string, streak: number) {
  if (!lastPracticeDate) return 1;
  const d = (Date.parse(today) - Date.parse(lastPracticeDate)) / 86400000;
  return d === 0 ? streak : d === 1 ? streak + 1 : 1;
}
