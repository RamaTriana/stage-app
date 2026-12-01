-- STAGE: paste this whole file once into Supabase → SQL Editor → Run. (schema + access rules + starter data)

-- STAGE schema generated from STAGE_Diagrams.drawio (Gambar 56 – ERD) and SRS_STAGE data dictionary (Tabel 44–62).
-- 19 tables. Run in Supabase SQL editor or with `supabase db push`.

create extension if not exists pgcrypto;

create type users_role as enum ('mahasiswa', 'peer_mentor', 'admin');
create type users_mentor_status as enum ('none', 'pending', 'verified', 'rejected');
create type skill_level as enum ('pemula', 'menengah', 'mahir');
create type lang_mix as enum ('id', 'en', 'mix');
create type modules_stage as enum ('anxiety', 'structure', 'delivery', 'storytelling', 'qa', 'impact');
create type drills_drill_type as enum ('script', 'impromptu', 'roleplay');
create type drills_scenario as enum ('umum', 'presentasi_kelas', 'pitching', 'mc', 'sidang_skripsi', 'interview');
create type drills_language as enum ('id', 'en');
create type stage_presets_formality as enum ('santai', 'semi_formal', 'formal');
create type stage_presets_reaction_profile as enum ('suportif', 'netral', 'kritis');
create type module_progress_status as enum ('locked', 'in_progress', 'completed');
create type peer_mode as enum ('voice', 'video');
create type match_requests_status as enum ('open', 'matched', 'expired', 'cancelled');
create type peer_sessions_status as enum ('scheduled', 'live', 'completed', 'cancelled');
create type recordings_mode as enum ('baseline', 'freestyle', 'script', 'drill', 'roleplay', 'stage', 'peer', 'coach');
create type recordings_status as enum ('queued', 'uploaded', 'processing', 'done', 'failed');
create type coaching_tips_category as enum ('filler', 'pace', 'clarity', 'energy', 'confidence', 'structure');
create type coaching_tips_source as enum ('gemini', 'template');
create type peer_reviews_status as enum ('requested', 'submitted', 'reported', 'hidden');
create type opportunities_category as enum ('mc', 'presentasi_organisasi', 'pitching', 'lomba', 'study_group');
create type opportunities_status as enum ('pending', 'published', 'rejected', 'closed');
create type opportunity_applications_status as enum ('submitted', 'shortlisted', 'accepted', 'rejected');
create type certificates_cert_type as enum ('modul', 'path', 'skor');
create type coach_sessions_persona as enum ('suportif', 'tegas', 'penguji_sidang', 'teman_santai');
create type coach_sessions_status as enum ('connecting', 'live', 'ended', 'failed');
create type notifications_type as enum ('streak', 'match', 'review', 'opportunity', 'moderation', 'system');

create table users (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name varchar(100),
  email varchar(150) unique,
  university varchar(150),
  major varchar(100),
  role users_role not null default 'mahasiswa',
  mentor_status users_mentor_status not null default 'none',
  skill_level skill_level,
  baseline_score numeric(5,2),
  preferred_lang lang_mix not null default 'id',
  low_bandwidth boolean not null default false,
  consent_store_audio boolean not null default false,
  share_progress boolean not null default false,
  streak_count int not null default 0,
  last_practice_date date,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table modules (
  id bigint generated always as identity primary key,
  order_no smallint,
  stage modules_stage,
  title varchar(120),
  content_md text,
  min_pass_score numeric(5,2),
  is_published boolean not null default false
);
create table drills (
  id bigint generated always as identity primary key,
  module_id bigint not null references modules(id) on delete cascade,
  title varchar(120),
  drill_type drills_drill_type,
  scenario drills_scenario,
  prompt_text text,
  script_text text,
  target_sec smallint,
  language drills_language,
  is_published boolean not null default false
);
create table stage_presets (
  id bigint generated always as identity primary key,
  name varchar(80),
  audience_size smallint,
  formality stage_presets_formality,
  reaction_profile stage_presets_reaction_profile,
  is_active boolean not null default true
);
create table module_progress (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  module_id bigint not null references modules(id) on delete cascade,
  status module_progress_status not null default 'locked',
  best_score numeric(5,2),
  completed_at timestamptz
);
create table org_groups (
  id bigint generated always as identity primary key,
  mentor_id uuid not null references users(id) on delete cascade,
  name varchar(100),
  organization varchar(150),
  invite_code varchar(12) unique,
  invite_expires_at timestamptz
);
create table group_members (
  id bigint generated always as identity primary key,
  group_id bigint not null references org_groups(id) on delete cascade,
  user_id uuid not null references users(id) on delete cascade,
  joined_at timestamptz not null default now()
);
create table match_requests (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  topic varchar(100),
  language lang_mix,
  mode peer_mode,
  slot_start timestamptz,
  slot_end timestamptz,
  status match_requests_status not null default 'open',
  created_at timestamptz not null default now()
);
create table peer_sessions (
  id bigint generated always as identity primary key,
  match_request_id bigint references match_requests(id) on delete set null,
  group_id bigint references org_groups(id) on delete set null,
  user_a_id uuid not null references users(id) on delete cascade,
  user_b_id uuid references users(id) on delete set null,
  topic varchar(100),
  mode peer_mode,
  scheduled_at timestamptz,
  room_key varchar(64) unique,
  match_score numeric(4,3),
  status peer_sessions_status not null default 'scheduled'
);
create table recordings (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  drill_id bigint references drills(id) on delete set null,
  stage_preset_id bigint references stage_presets(id) on delete set null,
  peer_session_id bigint references peer_sessions(id) on delete set null,
  mode recordings_mode,
  language lang_mix,
  duration_sec numeric(6,2),
  audio_path varchar(255),
  prosody jsonb,
  client_uuid uuid unique,
  status recordings_status not null default 'queued',
  created_at timestamptz not null default now()
);
create table analysis_results (
  id bigint generated always as identity primary key,
  recording_id bigint not null unique references recordings(id) on delete cascade,
  transcript text,
  words jsonb,
  detected_lang varchar(5),
  wpm numeric(5,1),
  filler_count int,
  filler_per_min numeric(5,2),
  pause_ratio numeric(4,3),
  clarity numeric(5,2),
  energy numeric(5,2),
  confidence numeric(5,2),
  volume_consistency numeric(5,2),
  conciseness numeric(5,2),
  overall_score numeric(5,2),
  created_at timestamptz not null default now()
);
create table coaching_tips (
  id bigint generated always as identity primary key,
  analysis_id bigint not null references analysis_results(id) on delete cascade,
  category coaching_tips_category,
  at_second numeric(6,2),
  tip_text text,
  source coaching_tips_source not null default 'template',
  language varchar(5)
);
create table peer_reviews (
  id bigint generated always as identity primary key,
  recording_id bigint not null references recordings(id) on delete cascade,
  requester_id uuid not null references users(id) on delete cascade,
  reviewer_id uuid references users(id) on delete set null,
  structure_score smallint,
  delivery_score smallint,
  clarity_score smallint,
  engagement_score smallint,
  confidence_score smallint,
  comment text,
  is_anonymous boolean not null default true,
  status peer_reviews_status not null default 'requested',
  report_reason text,
  submitted_at timestamptz
);
create table portfolios (
  id bigint generated always as identity primary key,
  user_id uuid not null unique references users(id) on delete cascade,
  campus_ready_score numeric(5,2),
  share_slug varchar(40) unique,
  is_public boolean not null default false,
  highlight_recording_id bigint references recordings(id) on delete set null,
  pdf_path varchar(255),
  updated_at timestamptz not null default now()
);
create table opportunities (
  id bigint generated always as identity primary key,
  posted_by uuid references users(id) on delete set null,
  verified_by uuid references users(id) on delete set null,
  title varchar(150),
  category opportunities_category,
  organizer varchar(150),
  description text,
  min_level skill_level,
  min_campus_score numeric(5,2),
  location varchar(150),
  deadline date,
  status opportunities_status not null default 'pending',
  created_at timestamptz not null default now()
);
create table opportunity_applications (
  id bigint generated always as identity primary key,
  opportunity_id bigint not null references opportunities(id) on delete cascade,
  user_id uuid not null references users(id) on delete cascade,
  portfolio_id bigint references portfolios(id) on delete set null,
  status opportunity_applications_status not null default 'submitted',
  applied_at timestamptz not null default now()
);
create table certificates (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  module_id bigint references modules(id) on delete set null,
  cert_type certificates_cert_type,
  cert_no varchar(40) unique,
  title varchar(150),
  file_path varchar(255),
  issued_at timestamptz not null default now()
);
create table coach_sessions (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  persona coach_sessions_persona,
  language lang_mix,
  topic varchar(150),
  context_consent boolean not null default false,
  status coach_sessions_status not null default 'connecting',
  started_at timestamptz,
  ended_at timestamptz,
  duration_sec int,
  turn_count int,
  transcript jsonb,
  summary jsonb,
  audio_path varchar(255),
  created_at timestamptz not null default now()
);
create table notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references users(id) on delete cascade,
  type notifications_type,
  message varchar(255),
  link_url varchar(255),
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  coach_session_id bigint references coach_sessions(id) on delete set null
);


-- rubric scores 1–5 (KF-14) and score ranges
alter table peer_reviews add constraint peer_reviews_scores_chk check (structure_score between 1 and 5 and delivery_score between 1 and 5 and clarity_score between 1 and 5 and engagement_score between 1 and 5 and confidence_score between 1 and 5);
alter table peer_reviews add constraint peer_reviews_not_self check (reviewer_id is distinct from requester_id);
alter table module_progress add constraint module_progress_unique unique (user_id, module_id);
alter table opportunity_applications add constraint opportunity_applications_unique unique (opportunity_id, user_id);
alter table group_members add constraint group_members_unique unique (group_id, user_id);

-- indexes for the main queries
create index on recordings (user_id, created_at desc);
create index on analysis_results (created_at desc);
create index on peer_reviews (reviewer_id, status);
create index on peer_reviews (requester_id);
create index on match_requests (status, slot_start);
create index on opportunities (status, deadline);
create index on notifications (user_id, is_read, created_at desc);

-- Row-level security for STAGE (KNF security, BR-04 anonymous reviews, BR-08 audio consent).
-- Rule of thumb: a row is readable/writable by its owner; admins can moderate;
-- analysis results, tips, notifications and points are written only by the server (service role, bypasses RLS).

-- helpers ------------------------------------------------------------------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from users where id = auth.uid() and role = 'admin');
$$;

create or replace function public.is_verified_mentor() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from users where id = auth.uid() and role = 'peer_mentor' and mentor_status = 'verified');
$$;

-- profile row is created automatically after sign-up (KF-01/02)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into users (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''), new.email)
  on conflict (id) do nothing;
  insert into portfolios (user_id, share_slug) values (new.id, substr(md5(new.id::text), 1, 10))
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- users cannot promote themselves (role, mentor_status, level, streak are server/admin fields)
create or replace function public.guard_user_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role is distinct from old.role
       or new.skill_level is distinct from old.skill_level
       or new.baseline_score is distinct from old.baseline_score
       or new.streak_count is distinct from old.streak_count
       or (new.mentor_status is distinct from old.mentor_status
           and not (old.mentor_status in ('none','rejected') and new.mentor_status = 'pending')) then
      raise exception 'not allowed to change this field';
    end if;
  end if;
  return new;
end $$;
create trigger users_guard before update on users for each row execute function public.guard_user_fields();

-- enable RLS on all 19 tables --------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['users','modules','drills','stage_presets','module_progress','org_groups','group_members',
    'match_requests','peer_sessions','recordings','analysis_results','coaching_tips','peer_reviews','portfolios',
    'opportunities','opportunity_applications','certificates','coach_sessions','notifications'] loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- users
create policy users_self_read on users for select using (id = auth.uid() or public.is_admin());
create policy users_self_update on users for update using (id = auth.uid() or public.is_admin());

-- learning content: everyone signed in reads published content; admins manage it (KF-21)
create policy modules_read on modules for select using (is_published or public.is_admin());
create policy modules_admin on modules for all using (public.is_admin()) with check (public.is_admin());
create policy drills_read on drills for select using (is_published or public.is_admin());
create policy drills_admin on drills for all using (public.is_admin()) with check (public.is_admin());
create policy presets_read on stage_presets for select using (is_active or public.is_admin());
create policy presets_admin on stage_presets for all using (public.is_admin()) with check (public.is_admin());

-- own learning data
create policy progress_own on module_progress for select using (user_id = auth.uid() or public.is_admin());
create policy certificates_own on certificates for select using (user_id = auth.uid() or public.is_admin());
create policy notifications_own_read on notifications for select using (user_id = auth.uid());
create policy notifications_own_update on notifications for update using (user_id = auth.uid());
create policy coach_own on coach_sessions for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- recordings: owner, plus a reviewer who was asked to review this recording (KF-14)
create policy recordings_owner on recordings for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy recordings_reviewer_read on recordings for select using (
  exists (select 1 from peer_reviews r where r.recording_id = recordings.id and r.reviewer_id = auth.uid() and r.status = 'requested'));
create policy recordings_admin_read on recordings for select using (public.is_admin());

create policy analysis_read on analysis_results for select using (
  exists (select 1 from recordings r where r.id = analysis_results.recording_id
          and (r.user_id = auth.uid()
               or exists (select 1 from peer_reviews pr where pr.recording_id = r.id and pr.reviewer_id = auth.uid() and pr.status = 'requested'))));
create policy tips_read on coaching_tips for select using (
  exists (select 1 from analysis_results a join recordings r on r.id = a.recording_id
          where a.id = coaching_tips.analysis_id and r.user_id = auth.uid()));

-- matching (KF-13): own requests; sessions visible to both participants
create policy match_own on match_requests for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy sessions_participants on peer_sessions for select using (user_a_id = auth.uid() or user_b_id = auth.uid() or public.is_admin());
create policy sessions_participants_update on peer_sessions for update using (user_a_id = auth.uid() or user_b_id = auth.uid());

-- peer reviews (KF-14, BR-04): the reviewer sees and fills in the rows assigned to them.
-- The person who was reviewed never reads this table directly; they use the view below, which hides reviewer_id.
create policy reviews_reviewer_read on peer_reviews for select using (reviewer_id = auth.uid() or public.is_admin());
create policy reviews_reviewer_submit on peer_reviews for update
  using (reviewer_id = auth.uid() and status = 'requested')
  with check (reviewer_id = auth.uid() and status = 'submitted');
create policy reviews_admin on peer_reviews for update using (public.is_admin());
create policy reviews_request on peer_reviews for insert with check (
  requester_id = auth.uid() and status = 'requested'
  and exists (select 1 from recordings r where r.id = recording_id and r.user_id = auth.uid()));

create or replace view public.my_received_reviews with (security_barrier = true) as
  select pr.id, pr.recording_id, pr.structure_score, pr.delivery_score, pr.clarity_score,
         pr.engagement_score, pr.confidence_score, pr.comment, pr.status, pr.submitted_at
  from peer_reviews pr
  where pr.requester_id = auth.uid() and pr.status = 'submitted';
grant select on public.my_received_reviews to authenticated;

-- the requester may report a review they received (moderation, UC-22)
create or replace function public.report_review(review_id bigint, reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update peer_reviews set status = 'reported', report_reason = left(reason, 500)
  where id = review_id and requester_id = auth.uid() and status = 'submitted';
end $$;

-- portfolios (KF-16): owner manages; anyone can read a public one by slug through the function
create policy portfolio_own on portfolios for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create or replace function public.get_public_portfolio(slug text) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('full_name', u.full_name, 'university', u.university, 'skill_level', u.skill_level,
                           'campus_ready_score', p.campus_ready_score, 'reviewer_points',
                           10 * (select count(*) from peer_reviews r where r.reviewer_id = u.id and r.status = 'submitted'))
  from portfolios p join users u on u.id = p.user_id
  where p.share_slug = slug and p.is_public;
$$;
grant execute on function public.get_public_portfolio(text) to anon, authenticated;

-- opportunities (KF-15, KF-19): published items readable by all; verified mentors post (pending); admins verify
create policy opp_read on opportunities for select using (status = 'published' or posted_by = auth.uid() or public.is_admin());
create policy opp_mentor_insert on opportunities for insert with check (posted_by = auth.uid() and status = 'pending' and public.is_verified_mentor());
create policy opp_mentor_update on opportunities for update using (posted_by = auth.uid() and status in ('pending','published')) with check (posted_by = auth.uid());
create policy opp_admin on opportunities for all using (public.is_admin()) with check (public.is_admin());

create policy apps_own on opportunity_applications for select using (user_id = auth.uid());
create policy apps_apply on opportunity_applications for insert with check (
  user_id = auth.uid() and exists (select 1 from opportunities o where o.id = opportunity_id and o.status = 'published'));
create policy apps_poster_read on opportunity_applications for select using (
  exists (select 1 from opportunities o where o.id = opportunity_id and o.posted_by = auth.uid()));
create policy apps_poster_update on opportunity_applications for update using (
  exists (select 1 from opportunities o where o.id = opportunity_id and o.posted_by = auth.uid()));

-- organization groups (KF-20)
create policy groups_mentor on org_groups for all using (mentor_id = auth.uid()) with check (mentor_id = auth.uid() and public.is_verified_mentor());
create policy groups_member_read on org_groups for select using (
  exists (select 1 from group_members m where m.group_id = org_groups.id and m.user_id = auth.uid()));
create policy members_self on group_members for select using (user_id = auth.uid());
create policy members_mentor on group_members for all using (
  exists (select 1 from org_groups g where g.id = group_id and g.mentor_id = auth.uid()));

-- storage: private bucket "recordings", files stored under <user_id>/<file>
insert into storage.buckets (id, name, public) values ('recordings', 'recordings', false) on conflict (id) do nothing;
create policy rec_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'recordings' and (storage.foldername(name))[1] = auth.uid()::text);
create policy rec_read_own on storage.objects for select to authenticated
  using (bucket_id = 'recordings' and (storage.foldername(name))[1] = auth.uid()::text);
create policy rec_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'recordings' and (storage.foldername(name))[1] = auth.uid()::text);

-- Starter content for development and the pilot. Opportunities below are SAMPLE DATA (label them in the UI).
insert into modules (order_no, stage, title, content_md, min_pass_score, is_published) values
 (1, 'anxiety',      'Tenang di 30 detik pertama', 'Napas 4-4, kalimat pembuka yang dihafal, kontak mata ke tiga titik.', 65, true),
 (2, 'structure',    'Struktur PREP',              'Point – Reason – Example – Point untuk jawaban 60 detik.',              65, true),
 (3, 'delivery',     'Tempo dan jeda',             'Target 110–160 kata per menit; ganti filler dengan jeda diam.',         65, true),
 (4, 'storytelling', 'Cerita yang diingat',        'Konflik kecil, angka konkret, penutup yang kembali ke pembuka.',         65, true),
 (5, 'qa',           'Menjawab pertanyaan',        'Ulangi pertanyaan, jawab dengan PREP, akui batas jawaban.',              65, true),
 (6, 'impact',       'Penutup yang kuat',          'Satu ajakan jelas, satu kalimat yang bisa dikutip.',                    65, true);

insert into drills (module_id, title, drill_type, scenario, prompt_text, target_sec, language, is_published) values
 (1, 'Perkenalan 30 detik',        'impromptu', 'umum',             'Perkenalkan dirimu dan satu hal yang sedang kamu pelajari.', 30, 'id', true),
 (2, 'PREP: kenapa jurusanmu?',     'impromptu', 'interview',        'Jawab dengan PREP: kenapa kamu memilih jurusanmu?',          60, 'id', true),
 (3, 'Baca dengan jeda',            'script',    'presentasi_kelas', 'Bacakan paragraf berikut dengan jeda di setiap titik.',     60, 'id', true),
 (4, 'Cerita kegagalan kecil',      'impromptu', 'umum',             'Ceritakan satu kegagalan kecil dan apa pelajarannya.',      90, 'id', true),
 (5, 'Pertanyaan penguji',          'roleplay',  'sidang_skripsi',   'Penguji bertanya: kenapa kamu memilih metode ini?',         60, 'id', true),
 (6, 'Pitch 60 detik',              'roleplay',  'pitching',         'Pitch your project to a judge in 60 seconds.',              60, 'en', true),
 (6, 'MC opening',                  'roleplay',  'mc',               'Open a campus event and introduce the first speaker.',      45, 'en', true);

insert into stage_presets (name, audience_size, formality, reaction_profile, is_active) values
 ('Kelas kecil', 25, 'semi_formal', 'suportif', true),
 ('Sidang skripsi', 4, 'formal', 'kritis', true),
 ('Acara kampus', 200, 'santai', 'netral', true);

-- SAMPLE opportunities (replace with real items from pilot organizations; status published so the board is not empty)
insert into opportunities (title, category, organizer, description, min_level, min_campus_score, location, deadline, status) values
 ('[SAMPLE] Open call MC Dies Natalis', 'mc', 'Panitia Dies Natalis', 'Contoh data untuk pilot.', 'menengah', 60, 'Kampus', current_date + 20, 'published'),
 ('[SAMPLE] Study group public speaking', 'study_group', 'UKM Debat', 'Contoh data untuk pilot.', 'pemula', 0, 'Online', current_date + 30, 'published'),
 ('[SAMPLE] Presentasi program kerja', 'presentasi_organisasi', 'HIMA', 'Contoh data untuk pilot.', 'menengah', 55, 'Kampus', current_date + 25, 'published');
