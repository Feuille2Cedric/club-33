begin;
alter table public.club_ratings add column if not exists favorite_track_id text not null default '' check (length(favorite_track_id)<=80);
alter table public.club_ratings add column if not exists favorite_track_title text not null default '' check (length(favorite_track_title)<=180);
grant update(score,review,favorite_track_id,favorite_track_title) on public.club_ratings to anon,authenticated;

create or replace function public.club_week(selected_week date) returns jsonb
language sql stable security invoker set search_path = '' as $$
 select jsonb_build_object(
 'members',(select coalesce(jsonb_agg(to_jsonb(m) order by m.id),'[]'::jsonb) from public.club_members m),
 'albums',(select coalesce(jsonb_agg(to_jsonb(a)||jsonb_build_object('ratings',
   (select coalesce(jsonb_agg(jsonb_build_object('member_id',r.member_id,'score',r.score,'review',r.review,'favorite_track_id',r.favorite_track_id,'favorite_track_title',r.favorite_track_title) order by r.member_id),'[]'::jsonb)
    from public.club_ratings r where r.album_id=a.id)) order by a.member_id),'[]'::jsonb)
   from public.club_albums a where a.week=selected_week),
 'history',(select coalesce(jsonb_agg(to_jsonb(h) order by h.week desc),'[]'::jsonb) from (
   select a.week,count(distinct a.id) as album_count,count(r.score) as rating_count,round(avg(r.score),1) as average
   from public.club_albums a left join public.club_ratings r on r.album_id=a.id group by a.week
 ) h),
 'leaderboard',(select coalesce(jsonb_agg(to_jsonb(l) order by l.average is null,l.average desc,l.rating_count desc,l.album_count desc,l.name),'[]'::jsonb) from (
   select m.id as member_id,m.name,count(distinct a.id) as album_count,count(r.score) as rating_count,round(avg(r.score),1) as average
   from public.club_members m
   left join public.club_albums a on a.member_id=m.id
   left join public.club_ratings r on r.album_id=a.id
   group by m.id,m.name
 ) l));
$$;

drop function if exists public.club_rate(bigint,bigint,integer);
drop function if exists public.club_rate(bigint,bigint,integer,text);
create or replace function public.club_rate(selected_album bigint, selected_member bigint, new_score integer, new_review text default '', new_favorite_track_id text default '', new_favorite_track_title text default '')
returns void language sql security invoker set search_path = '' as $$
 insert into public.club_ratings(album_id,member_id,score,review,favorite_track_id,favorite_track_title)
 values(selected_album,selected_member,new_score,left(coalesce(new_review,''),600),left(coalesce(new_favorite_track_id,''),80),left(coalesce(new_favorite_track_title,''),180))
 on conflict(album_id,member_id) do update set score=excluded.score, review=excluded.review, favorite_track_id=excluded.favorite_track_id, favorite_track_title=excluded.favorite_track_title;
$$;
revoke all on function public.club_rate(bigint,bigint,integer,text,text,text) from public;
grant execute on function public.club_rate(bigint,bigint,integer,text,text,text) to anon,authenticated;
commit;
