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
