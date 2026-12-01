# STAGE – Student Training through AI Guidance and Evaluation

STACK 2026 by GDGoC ITB · Case 1: Smarter Campus and Learning · Team **Aku Cinta PNB** (Politeknik Negeri Bali)

Mobile-first web app where students practice public speaking in 30–90 second takes, get an explainable score in seconds, review each other anonymously, and build a portfolio matched to campus speaking opportunities.

## Status (updated 1 Dec 2026)

| Part | Status |
| --- | --- |
| Database: 19 tables, enums, row-level security, storage bucket | **Done** – tested on Postgres 16 with simulated users (13 access checks) |
| Metric engine (pace, fillers ID–EN, pauses, clarity, energy, confidence indicator, volume, conciseness) | **Done** – unit tests pass; filler rules identical to the V1 test notebook (10/10 parity) |
| Business rules (levels, Campus-Ready Score, peer match, Recommended label, streak, limits) | **Done** – unit tests |
| Prosody on the phone (loudness per second, pitch) | **Done** – unit tests on synthetic audio |
| `/api/analyze` (token check → Whisper → rules → Gemini tips → save → delete audio without consent) | Written, **not yet run** against a live Supabase project |
| Whisper and Gemini clients (template tips if Gemini fails) | Written; fallback tested offline, live calls not yet tested |
| Screens (recorder, result, learning path, dashboard, peer, board, portfolio) | **Not started** – ported from the hi-fi prototype in M4 |
| Peer matching UI, review flow, portfolio PDF, Opportunity Board | Not started (M5) |
| Planned for Final Day (16 Dec) | review → portfolio points, "Recommended" label + apply, tuning filler rules with V1/V2 |

The hi-fi prototype runs on **sample data**. Opportunities in `supabase/seed.sql` are **sample data** and are labeled `[SAMPLE]`.

## Run it

1. Create a Supabase project. In **SQL Editor**, run in order:
   `supabase/migrations/0001_schema.sql`, `supabase/migrations/0002_rls.sql`, then `supabase/seed.sql`.
2. Copy `.env.example` to `.env.local` and fill in the keys.
3. `npm install`
4. `npm test` – runs all unit tests (Node 22.18+).
5. `npm run dev` – open http://localhost:3000

Make yourself admin after signing up: `update users set role = 'admin' where email = 'you@example.com';`

## How a take is analyzed

1. The phone records, shows only a timer and level meter, then computes loudness and pitch and compresses to Opus.
2. Upload to the private `recordings` bucket (`<user_id>/<file>`), insert a `recordings` row with the prosody numbers.
3. `POST /api/analyze { recordingId }` checks the user, loads the audio and sends it to Whisper (word timestamps).
4. `src/lib/metrics` computes every score with fixed rules – same input, same score.
5. Gemini gets **metrics only** (no audio) and writes 3–5 tips; if it takes over 8 s or fails, template tips are used.
6. Results and tips are saved; the audio is deleted unless the user agreed to keep it.

V1 result (28–30 Nov, Whisper large-v3, automatic language + filler prompt): word error rate 9%, filler precision 1.00, recall 0.54, pace error 1.3%. Hesitation sounds (eh, em, um) are still missed most of the time; until a voiced-pause check is added, the UI must show filler counts as a minimum ("at least 3").

## Third-party resources

Next.js, React, Tailwind CSS (MIT) · Supabase · OpenAI Whisper (via an OpenAI-compatible API) · Google Gemini API · Node.js test runner. Design: Figma, draw.io.

## Material AI assistance

| Tool | How it was used | What the team did |
| --- | --- | --- |
| Claude (Anthropic) | Editing, survey analysis, diagrams, design, prototype code, V1 test notebook; generated this starter code (schema and RLS from our ERD/SRS, metric engine, rules, API route, tests) | Team designed the features, ERD, SRS, scoring rules and test scripts; every file is reviewed and tested by the team before use |
| ChatGPT, Gemini | Research and brainstorming | Team verified information against original sources |
| Whisper, Gemini API | Speech transcription, feedback tips, Coach AI (stretch) | Team developed the scoring rules and evaluation logic |
