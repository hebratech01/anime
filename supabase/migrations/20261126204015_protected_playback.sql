create schema anime_playback;
revoke all on schema anime_playback from public, anon, authenticated;
grant usage on schema anime_playback to service_role;

-- Only the trusted publication process installs a web release for its cleared countries.
create table anime_playback.media (
  listing_id uuid primary key references customer_catalog.listings(id),
  version_key text unique not null check (btrim(version_key) <> ''),
  object_path text not null unique check (object_path ~ '^[a-zA-Z0-9/_-]+[.]mp4$'),
  countries text[] not null check (cardinality(countries) > 0),
  duration_seconds integer not null check (duration_seconds > 0),
  platform_clearance_ref text not null check (btrim(platform_clearance_ref) <> ''),
  service_ready_ref text not null check (btrim(service_ready_ref) <> '')
);
create table anime_playback.authorizations (
  id uuid primary key default gen_random_uuid(), subscriber uuid not null,
  paid_period uuid not null references customer_catalog.paid_periods(id) on delete cascade,
  listing_id uuid not null references customer_catalog.listings(id),
  version_key text not null, title_key text not null, title text not null, season integer not null, episode integer not null,
  country text not null, duration_seconds integer not null, issued_at timestamptz not null, expires_at timestamptz not null,
  grant_ref text not null, media_validation_ref text not null, publication_ref text not null,
  platform_clearance_ref text not null, service_ready_ref text not null
);
create table anime_playback.attempts (
  authorization_id uuid primary key references anime_playback.authorizations on delete cascade,
  delivery_ref text not null unique check (btrim(delivery_ref) <> ''),
  started_at timestamptz not null
);
create table anime_playback.progress (
  authorization_id uuid not null references anime_playback.attempts on delete cascade,
  sequence integer not null check (sequence >= 0),
  coverage int4range not null check (not isempty(coverage)),
  delivered_ref text not null unique check (btrim(delivered_ref) <> ''),
  confirmed_end boolean not null, observed_at timestamptz not null,
  rate_numerator integer not null check(rate_numerator>0), rate_denominator integer not null check(rate_denominator>0),
  primary key (authorization_id,sequence)
);
create index playback_expiry on anime_playback.authorizations (issued_at);
alter table anime_playback.media enable row level security;
alter table anime_playback.authorizations enable row level security;
alter table anime_playback.attempts enable row level security;
alter table anime_playback.progress enable row level security;
insert into storage.buckets(id,name,public) values ('anime-licensed-media','anime-licensed-media',false);
create function public.anime_open_episode(p_actor uuid,p_listing uuid,p_country text)
returns table(authorization uuid,path text,expires timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  period_id uuid;
  end_at timestamptz;
  episode customer_catalog.listings;
  media anime_playback.media;
  current_time_utc timestamptz := clock_timestamp();
begin
  if p_country !~ '^[A-Z]{2}$' or p_country is null or not exists (
    select from public.portal_accounts where user_id=p_actor and account_type='subscriber' and status='active'
  ) or exists(select from public.staff_roles where user_id=p_actor) then return; end if;
  select (array_agg(id))[1],min(least(ends_at,terminated_at)) into period_id,end_at from customer_catalog.paid_periods
    where user_id=p_actor and activated_at<=current_time_utc and least(ends_at,terminated_at)>current_time_utc having count(*)=1;
  if period_id is null then return; end if;
  select * into episode from customer_catalog.listings l where l.id=p_listing and l.visible_from<=current_time_utc
    and (l.visible_until is null or l.visible_until>current_time_utc) and (l.withdrawn_at is null or l.withdrawn_at>current_time_utc);
  if not found then return; end if;
  select * into media from anime_playback.media m where m.listing_id=p_listing and p_country=any(m.countries);
  if not found then return; end if;
  expires:=least(current_time_utc + make_interval(secs=>media.duration_seconds + 1800),episode.visible_until,episode.withdrawn_at,end_at);
  insert into anime_playback.authorizations(subscriber,paid_period,listing_id,version_key,title_key,title,season,episode,country,duration_seconds,
    issued_at,expires_at,grant_ref,media_validation_ref,publication_ref,platform_clearance_ref,service_ready_ref)
    values(p_actor,period_id,p_listing,media.version_key,episode.title_key,episode.title,episode.season_number,episode.episode_number,p_country,media.duration_seconds,
    current_time_utc,expires,episode.grant_ref,episode.media_validation_ref,episode.publication_ref,media.platform_clearance_ref,media.service_ready_ref)
    returning id into authorization;
  path:=media.object_path; return next;
end $$;
revoke all on function public.anime_open_episode(uuid,uuid,text) from public,authenticated,anon;
grant execute on function public.anime_open_episode(uuid,uuid,text) to service_role;

-- A verified delivery adapter calls these only after matching the actual player and bytes.
create function public.anime_record_watch_start(p_authorization uuid,p_delivery_ref text,p_occurred timestamptz) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not exists(select from anime_playback.authorizations where id=p_authorization and p_occurred>=issued_at and p_occurred<expires_at
    and p_occurred <= statement_timestamp() and p_occurred > statement_timestamp()-interval '90 days') then raise exception 'Ineligible delivery'; end if;
  insert into anime_playback.attempts values(p_authorization,p_delivery_ref,p_occurred) on conflict(authorization_id) do nothing;
  if not exists(select from anime_playback.attempts where authorization_id=p_authorization and delivery_ref=p_delivery_ref and started_at=p_occurred)
    then raise exception 'Conflicting delivery'; end if;
end $$;
revoke all on function public.anime_record_watch_start(uuid,text,timestamptz) from public,authenticated,anon;
grant execute on function public.anime_record_watch_start(uuid,text,timestamptz) to service_role;
create function public.anime_record_watch_interval(p_authorization uuid,p_sequence integer,p_from integer,p_to integer,
 p_delivery_ref text,p_end boolean,p_occurred timestamptz,p_rate_num integer,p_rate_den integer) returns void
language plpgsql security definer set search_path='' as $$
declare duration integer; span int4range;
begin
 select g.duration_seconds into duration from anime_playback.authorizations g join anime_playback.attempts a on a.authorization_id=g.id
 where g.id=p_authorization and p_occurred>=a.started_at and p_occurred<g.expires_at and p_occurred<=statement_timestamp()
 and g.issued_at>statement_timestamp()-interval '90 days';
 if duration is null or p_from is null or p_to is null or greatest(0,p_from)>=least(duration,p_to) or (p_end and p_to<>duration)
 then raise exception 'Invalid content interval'; end if;
 span:=int4range(greatest(0,p_from),least(duration,p_to),'[)');
 insert into anime_playback.progress values(p_authorization,p_sequence,span,p_delivery_ref,p_end,p_occurred,p_rate_num,p_rate_den)
 on conflict(authorization_id,sequence) do nothing;
 if not exists(select from anime_playback.progress where authorization_id=p_authorization and sequence=p_sequence and coverage=span
 and delivered_ref=p_delivery_ref and confirmed_end=p_end and observed_at=p_occurred and rate_numerator=p_rate_num and rate_denominator=p_rate_den)
 then raise exception 'Conflicting progress'; end if;
end $$;
revoke all on function public.anime_record_watch_interval(uuid,integer,integer,integer,text,boolean,timestamptz,integer,integer) from public,authenticated,anon;
grant execute on function public.anime_record_watch_interval(uuid,integer,integer,integer,text,boolean,timestamptz,integer,integer) to service_role;

create function public.anime_viewing_report(p_from date,p_to date,p_title text default null,p_level text default 'title',p_date_level text default 'month')
returns table(period date,title_id text,title_name text,season_number integer,episode_number integer,starts bigint,completions bigint,viewers bigint,content_seconds bigint)
language sql stable security definer set search_path='' as $$
with per_attempt as (
 select g.title_key,g.title,g.season,g.episode,g.subscriber,a.started_at,
 (select bool_or(confirmed_end) from anime_playback.progress p where p.authorization_id=g.id) as finished,
 (select sum(upper(r)-lower(r)) from unnest((select range_agg(coverage) from anime_playback.progress p where p.authorization_id=g.id)) r) as seconds
 from anime_playback.authorizations g join anime_playback.attempts a on a.authorization_id=g.id
 where a.started_at >= (p_from::timestamp at time zone 'Asia/Manila') and a.started_at < ((p_to+1)::timestamp at time zone 'Asia/Manila')
 and a.started_at>statement_timestamp()-interval '90 days' and (p_title is null or g.title_key=p_title)
 and p_level in ('title','season','episode') and p_date_level in ('month','quarter','year')
)
select date_trunc(p_date_level,started_at at time zone 'Asia/Manila')::date,title_key,max(title),
 case when p_level in ('season','episode') then season end,case when p_level='episode' then episode end,
 count(*),count(*) filter(where finished),count(distinct subscriber),sum(coalesce(seconds,0))::bigint
 from per_attempt group by 1,2,4,5 order by 1,3,4,5
$$;
revoke all on function public.anime_viewing_report(date,date,text,text,text) from public,authenticated,anon;
grant execute on function public.anime_viewing_report(date,date,text,text,text) to service_role;

create extension if not exists pg_cron;
select cron.schedule('expire-anime-playback-evidence','17 * * * *',
  'delete from anime_playback.authorizations where issued_at <= now() - interval ''90 days''');
alter table anime_playback.authorizations add column first_bytes_at timestamptz;
create function public.anime_delivery_path(p_actor uuid,p_authorization uuid,p_country text)
returns text language sql stable security definer set search_path='' as $$
  select m.object_path from anime_playback.authorizations g join anime_playback.media m on m.listing_id=g.listing_id and m.version_key=g.version_key
  join customer_catalog.listings l on l.id=m.listing_id join customer_catalog.paid_periods e on e.id=g.paid_period
  join public.portal_accounts a on a.user_id=g.subscriber
  where g.id=p_authorization and g.subscriber=p_actor and g.country=p_country and p_country=any(m.countries)
  and a.status='active' and a.account_type='subscriber' and not exists(select from public.staff_roles s where s.user_id=p_actor)
  and statement_timestamp()<least(g.expires_at,l.withdrawn_at,l.visible_until,e.ends_at,e.terminated_at)
  and l.visible_from<=statement_timestamp() and l.grant_ref=g.grant_ref and l.media_validation_ref=g.media_validation_ref
  and l.publication_ref=g.publication_ref and m.platform_clearance_ref=g.platform_clearance_ref and m.service_ready_ref=g.service_ready_ref
$$;
create function public.anime_observe_delivery(p_actor uuid,p_authorization uuid,p_country text,p_playing boolean) returns void
language plpgsql security definer set search_path='' as $$
declare g anime_playback.authorizations;
begin
 if public.anime_delivery_path(p_actor,p_authorization,p_country) is null then raise exception 'Delivery unavailable'; end if;
 select * into strict g from anime_playback.authorizations where id=p_authorization for update;
 if not p_playing then
   update anime_playback.authorizations set first_bytes_at=clock_timestamp() where id=g.id and first_bytes_at is null;
 elsif g.first_bytes_at is not null and not exists(select from anime_playback.attempts where authorization_id=g.id) then
   perform public.anime_record_watch_start(g.id,'stream:'||g.id,statement_timestamp());
 end if;
end $$;
revoke all on function public.anime_delivery_path(uuid,uuid,text),public.anime_observe_delivery(uuid,uuid,text,boolean) from public,authenticated,anon;
grant execute on function public.anime_delivery_path(uuid,uuid,text),public.anime_observe_delivery(uuid,uuid,text,boolean) to service_role;
