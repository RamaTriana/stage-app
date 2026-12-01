-- Local check of the access rules (no Supabase needed): psql -f local_supabase_stub.sql, then both migrations, then this file.
grant select, insert, update, delete on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to authenticated;
insert into auth.users (id, email) values
 ('11111111-1111-1111-1111-111111111111','a@x.id'),('22222222-2222-2222-2222-222222222222','b@x.id'),('33333333-3333-3333-3333-333333333333','admin@x.id');
update users set role='admin' where id='33333333-3333-3333-3333-333333333333';
insert into modules (order_no, stage, title, min_pass_score, is_published) values (1,'anxiety','Calm start',65,true),(2,'structure','Draft',65,false);
-- as student A
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select 'T1 A sees own profile only', count(*) from users;
select 'T2 A sees published modules', count(*) from modules;
insert into recordings (user_id, mode, language, duration_sec, status) values (auth.uid(),'drill','mix',60,'uploaded');
insert into peer_reviews (recording_id, requester_id, reviewer_id, status) select id, auth.uid(), '22222222-2222-2222-2222-222222222222','requested' from recordings;
update users set mentor_status='pending' where id=auth.uid();
select 'T3 A applied as mentor', mentor_status from users;
do $$ begin update users set role='admin' where id=auth.uid(); raise notice 'T4 FAIL: role changed'; exception when others then raise notice 'T4 OK: role change blocked'; end $$;
-- as student B (reviewer)
select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
select 'T5 B sees recording to review', count(*) from recordings;
update peer_reviews set structure_score=4, delivery_score=4, clarity_score=5, engagement_score=3, confidence_score=4, comment='Good hook', status='submitted', submitted_at=now() where reviewer_id=auth.uid();
select 'T6 B review submitted', status from peer_reviews;
select 'T7 B no longer sees recording', count(*) from recordings;
do $$ begin insert into opportunities (posted_by, title, status) values (auth.uid(),'MC call','pending'); raise notice 'T8 FAIL'; exception when others then raise notice 'T8 OK: non-mentor cannot post'; end $$;
-- back to A
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select 'T9 A cannot read peer_reviews table', count(*) from peer_reviews;
select 'T10 A reads anonymous review', comment from my_received_reviews;
select 'T11 view has no reviewer column', count(*) from information_schema.columns where table_name='my_received_reviews' and column_name='reviewer_id';
update portfolios set is_public=true where user_id=auth.uid();
reset role;
set role anon;
select 'T12 public portfolio by slug', get_public_portfolio((select share_slug from portfolios where user_id='11111111-1111-1111-1111-111111111111'))->>'reviewer_points' ;
reset role;
select 'T13 B reviewer points', get_public_portfolio(null) is null;
