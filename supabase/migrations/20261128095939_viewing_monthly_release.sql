-- Source-steward functions are private. A service account may fetch only an approved packet.
create table anime_playback.excluded_attempt (
  authorization_id uuid primary key references anime_playback.attempts on delete cascade,
  reason text not null check(reason in ('test','bot','invalid_delivery')),
  evidence_ref text not null check(btrim(evidence_ref)<>'')
);
create table anime_playback.viewing_month (
  month date not null check(extract(day from month)=1), revision integer not null check(revision>0),
  cutoff timestamptz not null, coverage_ref text not null check(btrim(coverage_ref)<>''),
  reconciliation_ref text not null check(btrim(reconciliation_ref)<>''), expected_starts bigint not null check(expected_starts>=0),
  expected_completions bigint not null check(expected_completions>=0), expected_seconds bigint not null check(expected_seconds>=0),
  prepared_at timestamptz not null default statement_timestamp(), packet jsonb not null,
  primary key(month,revision)
);
create table anime_playback.viewing_release (
  month date not null, revision integer not null,
  purpose_ref text not null check(btrim(purpose_ref)<>''), decision_ref text not null check(btrim(decision_ref)<>''),
  disclosure_ref text not null check(btrim(disclosure_ref)<>''), approved_from timestamptz not null,
  expires_at timestamptz not null, revoked_at timestamptz,
  primary key(month,revision), foreign key(month,revision) references anime_playback.viewing_month,
  check(expires_at>approved_from)
);
alter table anime_playback.excluded_attempt enable row level security;
alter table anime_playback.viewing_month enable row level security;
alter table anime_playback.viewing_release enable row level security;

create function anime_playback.prepare_viewing_month(p_month date,p_revision integer,p_cutoff timestamptz,p_expected_starts bigint,
 p_coverage_ref text,p_reconciliation_ref text,p_expected_completions bigint,p_expected_seconds bigint) returns jsonb language plpgsql security invoker set search_path='' as $$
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
end $$;
revoke all on function anime_playback.prepare_viewing_month(date,integer,timestamptz,bigint,text,text,bigint,bigint) from public,anon,authenticated,service_role;
create function public.anime_approved_viewing_export(p_month date,p_revision integer)
returns jsonb language sql stable security definer set search_path='' as $$
 select m.packet from anime_playback.viewing_month m join anime_playback.viewing_release a using(month,revision)
 where m.month=p_month and m.revision=p_revision and a.approved_from<=statement_timestamp() and a.expires_at>statement_timestamp()
 and (a.revoked_at is null or a.revoked_at>statement_timestamp())
 and m.month>=(date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')-interval '23 months')::date
 and not exists(select from anime_playback.viewing_month later where later.month=m.month and later.revision>m.revision)
$$;
revoke all on function public.anime_approved_viewing_export(date,integer) from public,anon,authenticated;
grant execute on function public.anime_approved_viewing_export(date,integer) to service_role;

create role anime_transfer_reader nologin;
grant usage on schema public to anime_transfer_reader;
grant execute on function public.anime_approved_viewing_export(date,integer) to anime_transfer_reader;
revoke all on all tables in schema anime_playback from anime_transfer_reader;
select cron.schedule('expire-anime-viewing-partitions','33 4 * * *',$retention$
  delete from anime_playback.viewing_release where month<(date_trunc('month',now() at time zone 'Asia/Manila')-interval '23 months')::date;
  delete from anime_playback.viewing_month where month<(date_trunc('month',now() at time zone 'Asia/Manila')-interval '23 months')::date;
$retention$);
