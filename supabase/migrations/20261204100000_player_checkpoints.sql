-- Slice 9A: browser checkpoints are operational observations, never verified playback evidence.
create table anime_playback.player_checkpoint (
 authorization_id uuid primary key references anime_playback.attempts(authorization_id) on delete cascade,
 sequence integer not null check(sequence between 1 and 1000000),
 position_seconds integer not null check(position_seconds>=0),
 state text not null check(state in ('playing','paused','ended')),
 observed_at timestamptz not null,
 sample_count integer not null default 1 check(sample_count>0)
);
alter table anime_playback.player_checkpoint enable row level security;
revoke all on anime_playback.player_checkpoint from public,anon,authenticated,service_role;

create function public.anime_record_player_sample(p_actor uuid,p_authorization uuid,p_country text,p_sequence integer,p_position integer,p_state text)
returns void language plpgsql security definer set search_path='' as $$
declare g anime_playback.authorizations; current_time_utc timestamptz:=statement_timestamp(); position_value integer; state_value text;
begin
 if p_actor is null or p_authorization is null or p_country is null or p_sequence is null or p_sequence not between 1 and 1000000 or p_position is null or p_position<0 or p_state is null or p_state not in ('playing','paused','ended') then raise exception 'Invalid player sample';end if;
 if public.anime_delivery_path(p_actor,p_authorization,p_country) is null then raise insufficient_privilege;end if;
 select * into strict g from anime_playback.authorizations where id=p_authorization and subscriber=p_actor for update;
 if g.first_bytes_at is null or p_position>g.duration_seconds+2 then raise exception 'No eligible media delivery or invalid position';end if;
 if p_state='playing' then perform public.anime_observe_delivery(p_actor,p_authorization,p_country,true);end if;
 if not exists(select 1 from anime_playback.attempts a where a.authorization_id=g.id) then return;end if;
 position_value:=least(p_position,g.duration_seconds);
 state_value:=case when p_state='ended' and position_value<greatest(0,g.duration_seconds-5) then 'paused' else p_state end;
 insert into anime_playback.player_checkpoint(authorization_id,sequence,position_seconds,state,observed_at)
 values(g.id,p_sequence,position_value,state_value,current_time_utc)
 on conflict(authorization_id) do update set sequence=excluded.sequence,position_seconds=excluded.position_seconds,
 state=excluded.state,observed_at=greatest(anime_playback.player_checkpoint.observed_at,excluded.observed_at),sample_count=anime_playback.player_checkpoint.sample_count+1
 where excluded.sequence>anime_playback.player_checkpoint.sequence and
 (excluded.state is distinct from anime_playback.player_checkpoint.state or excluded.observed_at>=anime_playback.player_checkpoint.observed_at+interval '1 second');
end $$;
revoke all on function public.anime_record_player_sample(uuid,uuid,text,integer,integer,text) from public,anon,authenticated,service_role;
grant execute on function public.anime_record_player_sample(uuid,uuid,text,integer,integer,text) to service_role;

-- Resume is a convenience feature; this does not change the evidence/report ledgers.
create or replace function anime_playback.resume_points(p_actor uuid)
returns table(listing_id uuid,position_seconds integer,last_progress timestamptz)
language sql stable set search_path='' as $$
 with attempts as (
  select g.id,g.listing_id,g.duration_seconds from anime_playback.authorizations g
  join anime_playback.attempts a on a.authorization_id=g.id
  join anime_playback.media m on m.listing_id=g.listing_id and m.version_key=g.version_key
  where g.subscriber=p_actor and a.started_at>statement_timestamp()-interval '90 days'
 ), verified as (
  select a.id,a.listing_id,a.duration_seconds,range_agg(p.coverage) covered,max(p.observed_at) observed_at,bool_or(p.confirmed_end) ended
  from attempts a join anime_playback.progress p on p.authorization_id=a.id group by a.id,a.listing_id,a.duration_seconds
 ), candidates as (
  select v.id,v.listing_id,v.duration_seconds,case when v.ended then 0 else (select upper(r) from unnest(v.covered) r where lower(r)=0) end as pos,v.observed_at,v.ended,1 as priority from verified v
  union all
  select a.id,a.listing_id,a.duration_seconds,c.position_seconds,c.observed_at,c.state='ended',0 from attempts a join anime_playback.player_checkpoint c on c.authorization_id=a.id
 ), latest as (
  select distinct on(c.listing_id) c.* from candidates c where c.pos is not null order by c.listing_id,c.observed_at desc,c.priority desc,c.id
 )
 select l.listing_id,l.pos,l.observed_at from latest l where not l.ended and l.pos>0 and l.pos<l.duration_seconds
$$;

-- Operational sampling coverage, not a viewing-duration or completion measure.
create function public.anime_player_sample_coverage(p_from date,p_to date,p_title text default null,p_season integer default null)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('eligible_starts',count(*),'sampled_starts',count(c.authorization_id),'last_sample_at',max(c.observed_at))
 from anime_playback.attempts a join anime_playback.authorizations g on g.id=a.authorization_id
 left join anime_playback.player_checkpoint c on c.authorization_id=a.authorization_id
 where p_from is not null and p_to is not null and p_from<=p_to and p_to-p_from<=90
 and a.started_at >= (p_from::timestamp at time zone 'Asia/Manila')
 and a.started_at < ((p_to+1)::timestamp at time zone 'Asia/Manila')
 and a.started_at>statement_timestamp()-interval '90 days'
 and (p_title is null or g.title_key=p_title) and (p_season is null or g.season=p_season)
$$;
revoke all on function public.anime_player_sample_coverage(date,date,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.anime_player_sample_coverage(date,date,text,integer) to service_role;
