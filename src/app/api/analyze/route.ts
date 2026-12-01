// POST /api/analyze  { recordingId }
// The seven steps of proposal Figure 4: check token → load take → Whisper → rules → Gemini tips → save → delete audio without consent.
import { NextResponse } from 'next/server';
import { userClient, serviceClient } from '@/lib/supabase/server';
import { transcribe } from '@/lib/ai/whisper';
import { coachingTips } from '@/lib/ai/tips';
import { computeMetrics, levelFromBaseline, type Prosody } from '@/lib/metrics/metrics';
import { LIMITS, nextStreak } from '@/lib/rules';

export const runtime = 'nodejs';
export const maxDuration = 60;

export async function POST(req: Request) {
  // 1–2. who is calling (RLS-scoped client) and is the recording theirs?
  const supa = await userClient();
  const { data: auth } = await supa.auth.getUser();
  if (!auth.user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  const { recordingId } = (await req.json()) as { recordingId: number };
  const { data: rec } = await supa.from('recordings').select('*').eq('id', recordingId).single();
  if (!rec || rec.user_id !== auth.user.id) return NextResponse.json({ error: 'not found' }, { status: 404 });

  const admin = serviceClient();
  const today = new Date().toISOString().slice(0, 10);
  const { count } = await admin.from('recordings').select('id', { count: 'exact', head: true })
    .eq('user_id', auth.user.id).gte('created_at', today).in('status', ['processing', 'done']);
  if ((count ?? 0) >= LIMITS.analysesPerDay) return NextResponse.json({ error: 'daily limit reached (30)' }, { status: 429 });

  await admin.from('recordings').update({ status: 'processing' }).eq('id', rec.id);
  try {
    // 3. load audio from private storage
    const { data: audio, error: dl } = await admin.storage.from('recordings').download(rec.audio_path);
    if (dl || !audio) throw new Error('audio missing');

    // 4. Whisper: timed transcript
    const tr = await transcribe(audio, { language: rec.language, filename: rec.audio_path.split('/').pop() });
    const speech = tr.words.length ? tr.words.at(-1)!.end - tr.words[0].start : 0;
    if (speech < LIMITS.minSpeechSec) {
      await admin.from('recordings').update({ status: 'failed' }).eq('id', rec.id);
      return NextResponse.json({ error: 'too short — please record at least 20 seconds of speech' }, { status: 422 });
    }

    // 5. rules compute every metric (same input → same score)
    const m = computeMetrics({ words: tr.words, durationSec: Number(rec.duration_sec) || tr.durationSec, prosody: rec.prosody as Prosody, transcript: tr.text });

    // 6. tips from metrics only; template fallback inside
    const lang = tr.language?.startsWith('en') ? 'en' : 'id';
    const tips = await coachingTips(m, lang);

    // 7. save results
    const { data: ar, error: e1 } = await admin.from('analysis_results').insert({
      recording_id: rec.id, transcript: tr.text, words: tr.words, detected_lang: tr.language?.slice(0, 5) ?? null,
      wpm: m.wpm, filler_count: m.fillerCount, filler_per_min: m.fillerPerMin, pause_ratio: m.pauseRatio,
      clarity: m.scores.clarity, energy: m.scores.energy, confidence: m.scores.confidence,
      volume_consistency: m.scores.volume, conciseness: m.scores.conciseness, overall_score: m.overall,
    }).select('id').single();
    if (e1 || !ar) throw e1 ?? new Error('save failed');
    await admin.from('coaching_tips').insert(tips.map((t) => ({ ...t, analysis_id: ar.id, language: lang })));

    // audio is kept only with consent (BR-08)
    const { data: user } = await admin.from('users').select('consent_store_audio, streak_count, last_practice_date, skill_level').eq('id', auth.user.id).single();
    if (!user?.consent_store_audio) {
      await admin.storage.from('recordings').remove([rec.audio_path]);
      await admin.from('recordings').update({ audio_path: null }).eq('id', rec.id);
    }
    const patch: Record<string, unknown> = {
      streak_count: nextStreak(user?.last_practice_date ?? null, today, user?.streak_count ?? 0),
      last_practice_date: today,
    };
    if (rec.mode === 'baseline') Object.assign(patch, { baseline_score: m.overall, skill_level: levelFromBaseline(m.overall) });
    await admin.from('users').update(patch).eq('id', auth.user.id);
    await admin.from('recordings').update({ status: 'done' }).eq('id', rec.id);
    await admin.from('notifications').insert({ user_id: auth.user.id, type: 'system', message: `Hasil latihan siap: skor ${m.overall}`, link_url: `/hasil/${rec.id}` });

    return NextResponse.json({ analysisId: ar.id, metrics: m, tips });
  } catch (err) {
    await admin.from('recordings').update({ status: 'failed' }).eq('id', rec.id);
    return NextResponse.json({ error: String((err as Error).message ?? err) }, { status: 500 });
  }
}
