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
