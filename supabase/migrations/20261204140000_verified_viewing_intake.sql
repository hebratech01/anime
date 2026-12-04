-- Slice 9E: source-attested final attempt coverage. No browser/client telemetry is promoted.
create table anime_playback.verified_attempt_receipt (
 authorization_id uuid primary key references anime_playback.attempts(authorization_id) on delete cascade,
 source_ref text not null unique check(length(btrim(source_ref)) between 1 and 300),
 coverage_ref text not null check(length(btrim(coverage_ref)) between 1 and 300),
 packet_digest text not null check(packet_digest ~ '^[a-f0-9]{64}$'),
 closed_at timestamptz not null, received_at timestamptz not null,
 event_count integer not null check(event_count between 0 and 1024),
 content_seconds integer not null check(content_seconds>=0), confirmed_end boolean not null
);
alter table anime_playback.verified_attempt_receipt enable row level security;
revoke all on anime_playback.verified_attempt_receipt from public,anon,authenticated,service_role;

-- Called only by a trusted server-side source adapter after independent source validation.
-- This API does not itself prove human attention or authenticate an external provider.
create function public.anime_ingest_verified_attempt(p_authorization uuid,p_version text,p_source_ref text,p_coverage_ref text,p_closed_at timestamptz,p_expected_seconds integer,p_expected_end boolean,p_events jsonb)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare g anime_playback.authorizations;a anime_playback.attempts; prior anime_playback.verified_attempt_receipt;
 fp text; ev jsonb; idx integer; f integer;t integer; rn integer;rd integer; event_at timestamptz; last_at timestamptz; finished boolean; ref text; actual_seconds bigint;actual_end boolean; n integer; now_at timestamptz:=statement_timestamp();
begin
 if p_authorization is null or length(btrim(coalesce(p_version,''))) not between 1 and 200 or length(btrim(coalesce(p_source_ref,''))) not between 1 and 300 or length(btrim(coalesce(p_coverage_ref,''))) not between 1 and 300 or p_closed_at is null or p_closed_at>now_at or p_expected_seconds is null or p_expected_seconds<0 or p_expected_end is null or jsonb_typeof(p_events) is distinct from 'array' or octet_length(p_events::text)>262144 then raise exception 'Invalid independent coverage packet';end if;
 n:=jsonb_array_length(p_events);if n>1024 then raise exception 'Too many coverage events';end if;
 select * into strict g from anime_playback.authorizations where id=p_authorization for update;
 select * into strict a from anime_playback.attempts where authorization_id=p_authorization;
 if g.version_key is distinct from p_version or g.first_bytes_at is null or g.issued_at<=now_at-interval '90 days' or p_closed_at<a.started_at or p_expected_seconds>g.duration_seconds or exists(select 1 from anime_playback.excluded_attempt where authorization_id=p_authorization) then raise exception 'Ineligible verified attempt';end if;
 fp:=encode(extensions.digest(jsonb_build_object('authorization',p_authorization,'version',p_version,'source_ref',btrim(p_source_ref),'coverage_ref',btrim(p_coverage_ref),'closed_at',p_closed_at,'seconds',p_expected_seconds,'ended',p_expected_end,'events',p_events)::text,'sha256'),'hex');
 select * into prior from anime_playback.verified_attempt_receipt where authorization_id=p_authorization;
 if found then
  if prior.packet_digest is distinct from fp then raise exception 'Conflicting final coverage';end if;
  return jsonb_build_object('digest',prior.packet_digest,'event_count',prior.event_count,'seconds',prior.content_seconds,'ended',prior.confirmed_end);
 end if;
 if exists(select 1 from anime_playback.progress where authorization_id=p_authorization) then raise exception 'Unsealed legacy progress requires independent reconciliation';end if;
 last_at:=a.started_at;
 for ev,idx in select value,ordinality::integer from jsonb_array_elements(p_events) with ordinality loop
  if jsonb_typeof(ev) is distinct from 'object' or not(ev ?& array['ref','from','to','occurred_at','ended','rate_num','rate_den']) or ev-array['ref','from','to','occurred_at','ended','rate_num','rate_den']<>'{}'::jsonb or jsonb_typeof(ev->'ref') is distinct from 'string' or length(btrim(coalesce(ev->>'ref',''))) not between 1 and 160 or jsonb_typeof(ev->'ended') is distinct from 'boolean' or jsonb_typeof(ev->'occurred_at') is distinct from 'string' or (ev->>'occurred_at')!~'(Z|[+-][0-9]{2}:[0-9]{2})$' then raise exception 'Invalid verified event';end if;
  if exists(select 1 from unnest(array['from','to','rate_num','rate_den']) k where jsonb_typeof(ev->k) is distinct from 'number' or (ev->>k)!~'^[0-9]{1,9}$') then raise exception 'Invalid verified interval integer';end if;
  f:=(ev->>'from')::integer;t:=(ev->>'to')::integer;rn:=(ev->>'rate_num')::integer;rd:=(ev->>'rate_den')::integer;event_at:=(ev->>'occurred_at')::timestamptz;finished:=(ev->>'ended')::boolean;
  if f<0 or t<=f or t>g.duration_seconds or rn not between 1 and 1000 or rd not between 1 and 1000 or event_at<last_at or event_at>p_closed_at or event_at>=g.expires_at or (finished and (t<>g.duration_seconds or idx<>n)) then raise exception 'Invalid interval bounds or event order';end if;
  ref:='verified:'||encode(extensions.digest(jsonb_build_array(btrim(p_source_ref),btrim(ev->>'ref'))::text,'sha256'),'hex');
  perform public.anime_record_watch_interval(p_authorization,idx,f,t,ref,finished,event_at,rn,rd);
  last_at:=event_at;
 end loop;
 select coalesce(sum(upper(r)-lower(r)),0) into actual_seconds from unnest((select range_agg(coverage) from anime_playback.progress where authorization_id=p_authorization)) r;
 select coalesce(bool_or(confirmed_end),false) into actual_end from anime_playback.progress where authorization_id=p_authorization;
 if actual_seconds is distinct from p_expected_seconds::bigint or actual_end is distinct from p_expected_end then raise exception 'Independent expected totals mismatch';end if;
 insert into anime_playback.verified_attempt_receipt values(p_authorization,btrim(p_source_ref),btrim(p_coverage_ref),fp,p_closed_at,now_at,n,p_expected_seconds,p_expected_end);
 return jsonb_build_object('digest',fp,'event_count',n,'seconds',actual_seconds,'ended',actual_end);
end $$;
revoke all on function public.anime_ingest_verified_attempt(uuid,text,text,text,timestamptz,integer,boolean,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.anime_ingest_verified_attempt(uuid,text,text,text,timestamptz,integer,boolean,jsonb) to service_role;
-- Existing raw interval writer is now internal to the atomic trusted-source intake.
revoke execute on function public.anime_record_watch_interval(uuid,integer,integer,integer,text,boolean,timestamptz,integer,integer) from public,anon,authenticated,service_role;

create function public.anime_verified_coverage(p_from date,p_to date,p_title text default null,p_season integer default null)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('eligible_starts',count(*),'sealed_starts',count(e.authorization_id),'last_received_at',max(e.received_at),'observed_at',statement_timestamp())
 from anime_playback.attempts a join anime_playback.authorizations g on g.id=a.authorization_id
 left join anime_playback.verified_attempt_receipt e on e.authorization_id=a.authorization_id
 where p_from is not null and p_to is not null and p_from<=p_to and p_to-p_from<=90
 and a.started_at >= (p_from::timestamp at time zone 'Asia/Manila') and a.started_at < ((p_to+1)::timestamp at time zone 'Asia/Manila')
 and a.started_at>statement_timestamp()-interval '90 days' and not exists(select 1 from anime_playback.excluded_attempt x where x.authorization_id=a.authorization_id)
 and (p_title is null or g.title_key=p_title) and (p_season is null or g.season=p_season)
$$;
revoke all on function public.anime_verified_coverage(date,date,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.anime_verified_coverage(date,date,text,integer) to service_role;

create or replace function public.anime_viewing_report(p_from date,p_to date,p_title text default null,p_level text default 'title',p_date_level text default 'month')
returns table(period date,title_id text,title_name text,season_number integer,episode_number integer,starts bigint,completions bigint,viewers bigint,content_seconds bigint)
language sql stable security definer set search_path='' as $$
 with per_attempt as (
 select g.title_key,g.title,g.season,g.episode,g.subscriber,a.started_at,e.authorization_id as sealed,e.confirmed_end,e.content_seconds
 from anime_playback.authorizations g join anime_playback.attempts a on a.authorization_id=g.id left join anime_playback.verified_attempt_receipt e on e.authorization_id=a.authorization_id
 where a.started_at >= (p_from::timestamp at time zone 'Asia/Manila') and a.started_at < ((p_to+1)::timestamp at time zone 'Asia/Manila')
 and p_from<=p_to and p_to-p_from<=90 and a.started_at>statement_timestamp()-interval '90 days' and (p_title is null or g.title_key=p_title)
 and p_level in ('title','season','episode') and p_date_level in ('month','quarter','year')
 and not exists(select 1 from anime_playback.excluded_attempt x where x.authorization_id=a.authorization_id)
 )
 select date_trunc(p_date_level,started_at at time zone 'Asia/Manila')::date,title_key,max(title),
 case when p_level in ('season','episode') then season end,case when p_level='episode' then episode end,count(*),
 case when count(sealed)=count(*) then count(*) filter(where confirmed_end) end,count(distinct subscriber),
 case when count(sealed)=count(*) then sum(content_seconds)::bigint end
 from per_attempt group by 1,2,4,5 order by 1,3,4,5
$$;

-- Local checkpoint coverage uses the same eligible start denominator.
create or replace function public.anime_player_sample_coverage(p_from date,p_to date,p_title text default null,p_season integer default null)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('eligible_starts',count(*),'sampled_starts',count(c.authorization_id),'last_sample_at',max(c.observed_at))
 from anime_playback.attempts a join anime_playback.authorizations g on g.id=a.authorization_id
 left join anime_playback.player_checkpoint c on c.authorization_id=a.authorization_id
 where p_from is not null and p_to is not null and p_from<=p_to and p_to-p_from<=90
 and a.started_at >= (p_from::timestamp at time zone 'Asia/Manila') and a.started_at < ((p_to+1)::timestamp at time zone 'Asia/Manila')
 and a.started_at>statement_timestamp()-interval '90 days' and not exists(select 1 from anime_playback.excluded_attempt x where x.authorization_id=a.authorization_id)
 and (p_title is null or g.title_key=p_title) and (p_season is null or g.season=p_season)
$$;

CREATE OR REPLACE FUNCTION anime_playback.prepare_viewing_month(p_month date, p_revision integer, p_cutoff timestamp with time zone, p_expected_starts bigint, p_coverage_ref text, p_reconciliation_ref text, p_expected_completions bigint, p_expected_seconds bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  lo timestamptz := p_month::timestamp at time zone 'Asia/Manila';
  hi timestamptz := (p_month+interval '1 month') at time zone 'Asia/Manila';
  prior anime_playback.viewing_month;
  last_revision integer;
  last_cutoff timestamptz;
  payload jsonb;
  actual bigint; actual_completions bigint; actual_seconds bigint;
begin
  if p_month is null or extract(day from p_month)<>1 or p_revision is null or p_cutoff is null or p_expected_starts is null
    or p_cutoff<hi or p_cutoff>statement_timestamp() then raise exception 'Invalid closed monthly partition'; end if;
  perform pg_advisory_xact_lock(86142,(p_month-date '2000-01-01'));
  select * into prior from anime_playback.viewing_month where month=p_month and revision=p_revision;
  if found then
    if (prior.cutoff,prior.expected_starts,prior.coverage_ref,prior.reconciliation_ref,prior.expected_completions,prior.expected_seconds) is distinct from
       (p_cutoff,p_expected_starts,p_coverage_ref,p_reconciliation_ref,p_expected_completions,p_expected_seconds) then raise exception 'Conflicting revision'; end if;
    return prior.packet;
  end if;
  -- Retention is measured on grant issuance. Allow for the longest possible outstanding grant.
  if lo <= statement_timestamp()-interval '90 days' or exists(
    select from anime_playback.authorizations where issued_at <= statement_timestamp()-interval '90 days' and expires_at>lo
  ) then raise exception 'Full source evidence outside retained window'; end if;
  select revision,cutoff into last_revision,last_cutoff from anime_playback.viewing_month where month=p_month order by revision desc limit 1;
  if p_revision<>coalesce(last_revision,0)+1 or p_cutoff<last_cutoff then raise exception 'Stale revision or cutoff'; end if;
  -- A start without independently attested final coverage is unknown, not a verified zero.
  if exists(select 1 from anime_playback.attempts a join anime_playback.authorizations g on g.id=a.authorization_id
    left join anime_playback.verified_attempt_receipt e on e.authorization_id=a.authorization_id
    where a.started_at>=lo and a.started_at<hi and not exists(select 1 from anime_playback.excluded_attempt x where x.authorization_id=a.authorization_id)
    and (e.authorization_id is null or e.received_at>p_cutoff or e.closed_at>p_cutoff
      or e.event_count<>(select count(*) from anime_playback.progress p where p.authorization_id=a.authorization_id and p.observed_at<=p_cutoff)))
  then raise exception 'Independent attempt coverage incomplete';end if;
  with attempts as (
    select a.authorization_id,g.title_key,g.subscriber,
      coalesce(bool_or(p.confirmed_end),false) as finished,range_agg(p.coverage) as spans
    from anime_playback.attempts a join anime_playback.authorizations g on g.id=a.authorization_id
      left join anime_playback.progress p on p.authorization_id=a.authorization_id and p.observed_at<=p_cutoff
    where a.started_at>=lo and a.started_at<hi and not exists(
      select from anime_playback.excluded_attempt x where x.authorization_id=a.authorization_id)
    group by a.authorization_id,g.title_key,g.subscriber
  ), titles as (
    select title_key,count(*) as starts,count(*) filter(where finished) as completions,count(distinct subscriber) as viewers,
      sum(coalesce((select sum(upper(r)-lower(r)) from unnest(spans) r),0))::bigint as seconds
    from attempts group by title_key
  )
  select coalesce(sum(starts),0),coalesce(sum(completions),0),coalesce(sum(seconds),0),jsonb_build_object('dataset','anime_title_viewing_monthly','version',1,'month',p_month,'revision',p_revision,
    'through_time',to_char(p_cutoff at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'coverage',case when bool_or(viewers<10) then 'withheld' when count(*)=0 then 'no_data' else 'released' end,
    'rows',case when bool_or(viewers<10) or count(*)=0 then '[]'::jsonb else jsonb_agg(
      jsonb_build_object('title_id',title_key,'watch_starts',starts,'watch_completions',completions,'title_distinct_viewers',viewers,'watch_seconds',seconds)
      order by title_key collate "C") end)
  into actual,actual_completions,actual_seconds,payload from titles;
  if (actual,actual_completions,actual_seconds) is distinct from (p_expected_starts,p_expected_completions,p_expected_seconds) then raise exception 'Source total mismatch'; end if;
  insert into anime_playback.viewing_month(month,revision,cutoff,coverage_ref,reconciliation_ref,expected_starts,expected_completions,expected_seconds,packet)
    values(p_month,p_revision,p_cutoff,p_coverage_ref,p_reconciliation_ref,p_expected_starts,p_expected_completions,p_expected_seconds,payload);
  return payload;
end $function$;
