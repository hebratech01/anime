create function department_cases.outcome_observation(p_case uuid,p_end date)
returns jsonb language plpgsql stable security invoker set search_path='' set timezone='UTC' as $$
declare hi timestamptz:=p_end::timestamp at time zone 'Asia/Manila';
lo timestamptz:=hi-interval '30 days';
begin
if p_end is null or p_end>(statement_timestamp() at time zone 'Asia/Manila')::date or p_end<(statement_timestamp() at time zone 'Asia/Manila')::date-7 then return null;end if;
if not exists(select 1 from department_cases.incoming where hq_case=p_case) then return null; end if;
return (
with requests as (
select distinct r.id from department_cases.execution_binding e
join supply_work.invitations i on i.brief_approval_id=e.brief_approval_id
join supply_work.items w on w.invitation_id=i.id
join commercial_work.request r on r.item_id=w.id
join commercial_work.contract c on c.request_id=r.id
where e.hq_case=p_case
), deliveries as (
select d.id from commercial_work.delivery d join requests r on r.id=d.request_id
join commercial_work.acceptance a on a.delivery_id=d.id and a.accepted_units>0
), released as (
select distinct rd.listing,c.version_key
from deliveries d join anime_playback.clearance_intake ci on ci.delivery_id=d.id
join anime_playback.release_clearances c on c.id=ci.clearance_id
join anime_playback.release_decisions rd on rd.clearance=c.id
join customer_catalog.listings l on l.id=rd.listing
where l.visible_from<hi and least(coalesce(l.visible_until,'infinity'::timestamptz),coalesce(l.withdrawn_at,'infinity'::timestamptz))>lo
), observed as (
select a.authorization_id, v.authorization_id as sealed,v.content_seconds,v.confirmed_end
from released r join anime_playback.authorizations g on g.listing_id=r.listing and g.version_key=r.version_key
join anime_playback.attempts a on a.authorization_id=g.id
left join anime_playback.verified_attempt_receipt v on v.authorization_id=g.id and v.received_at<hi
where a.started_at>=lo and a.started_at<hi and g.first_bytes_at is not null
and not exists(select 1 from anime_playback.excluded_attempt x where x.authorization_id=g.id)
)
select jsonb_build_object('from',lo,'through',hi,'kind','anime','linked_outputs',(select count(*) from released),
'starts',count(*)::text,'verified',count(sealed)::text,
'verified_seconds',case when count(*)=count(sealed) then coalesce(sum(content_seconds),0)::text end,
'verified_ends',case when count(*)=count(sealed) then count(*) filter(where confirmed_end)::text end)
from observed
); end $$;

revoke all on function department_cases.outcome_observation(uuid,date) from public,anon,authenticated,service_role;
alter table disclosure_review.delegation drop constraint delegation_scope_check;
alter table disclosure_review.delegation add constraint delegation_scope_check check(scope in ('proposal','findings','outcomes'));
create table department_cases.outcome_snapshot(
 id uuid primary key default gen_random_uuid(), hq_case uuid not null references department_cases.incoming(hq_case),
 window_end date not null, observation jsonb not null, digest text not null check(digest ~ '^[a-f0-9]{64}$'),
 prepared_by uuid not null references auth.users(id), prepared_at timestamptz not null default statement_timestamp(),
 unique(hq_case,window_end,digest)
);
create table department_cases.outcome_review(
 snapshot_id uuid primary key references department_cases.outcome_snapshot(id),
 reviewer uuid not null references auth.users(id), coverage_ref text not null check(length(btrim(coverage_ref)) between 1 and 300),
 reconciliation_ref text not null check(length(btrim(reconciliation_ref)) between 1 and 300),
 disclosure_ref text not null check(length(btrim(disclosure_ref)) between 1 and 300),
 approved_at timestamptz not null default statement_timestamp(), valid_until timestamptz not null,
 revoked_at timestamptz, revocation_ref text, check(valid_until>approved_at)
);
alter table department_cases.outcome_snapshot enable row level security;
alter table department_cases.outcome_review enable row level security;
revoke all on department_cases.outcome_snapshot,department_cases.outcome_review from public,anon,authenticated,service_role;
create function department_cases.outcome_digest(p jsonb) returns text language sql immutable strict security invoker set search_path='' as $$ select encode(sha256(convert_to(p::text,'UTF8')),'hex') $$;
revoke all on function department_cases.outcome_digest(jsonb) from public,anon,authenticated,service_role;
create function public.department_outcome_workspace(p_case uuid) returns jsonb
language plpgsql stable security definer set search_path='' set timezone='UTC' as $$
declare p jsonb; can_review boolean; day_end date:=(now() at time zone 'Asia/Manila')::date;
begin
perform commercial_work.admin(); can_review:=disclosure_review.allowed('outcomes');
if not exists(select 1 from department_cases.incoming where hq_case=p_case) then return null;end if;
p:=department_cases.outcome_observation(p_case,day_end);
return jsonb_build_object('candidate',p,'digest',department_cases.outcome_digest(p),'can_review',can_review,
'snapshots',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'window_end',s.window_end,'observation',s.observation,'digest',s.digest,'prepared_at',s.prepared_at,'approved_at',r.approved_at,'valid_until',r.valid_until,'revoked_at',r.revoked_at,
'current',department_cases.outcome_digest(department_cases.outcome_observation(s.hq_case,s.window_end)) is not distinct from s.digest,
'can_approve',can_review and s.prepared_by<>auth.uid() and r.snapshot_id is null and department_cases.outcome_digest(department_cases.outcome_observation(s.hq_case,s.window_end)) is not distinct from s.digest,
'can_withdraw',can_review and s.prepared_by<>auth.uid() and r.snapshot_id is not null and r.revoked_at is null) order by s.prepared_at desc),'[]'::jsonb)
from (select * from department_cases.outcome_snapshot where hq_case=p_case order by prepared_at desc limit 12) s left join department_cases.outcome_review r on r.snapshot_id=s.id));
end $$;
create function public.department_prepare_outcome(p_case uuid,p_digest text) returns uuid
language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid; p jsonb; day_end date:=(now() at time zone 'Asia/Manila')::date; out_id uuid;
begin
actor:=commercial_work.admin();
p:=department_cases.outcome_observation(p_case,day_end);
if p is null or coalesce((p->>'linked_outputs')::bigint,0)<=0 or p_digest is null or p_digest is distinct from department_cases.outcome_digest(p) then raise exception 'Exact nonempty linked observation required';end if;
insert into department_cases.outcome_snapshot(hq_case,window_end,observation,digest,prepared_by) values(p_case,day_end,p,p_digest,actor) on conflict(hq_case,window_end,digest) do nothing returning id into out_id;
if out_id is null then raise exception 'Snapshot already prepared';end if;
return out_id;
end $$;
create function public.department_review_outcome(p_id uuid,p_digest text,p_action text,p_coverage text,p_reconciliation text,p_disclosure text,p_until timestamptz) returns void
language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid; s department_cases.outcome_snapshot; p jsonb;
begin
actor:=commercial_work.admin();
if not disclosure_review.allowed('outcomes') then raise insufficient_privilege;end if;
select * into strict s from department_cases.outcome_snapshot where id=p_id for update;
if s.prepared_by=actor or p_digest is distinct from s.digest then raise insufficient_privilege;end if;
if p_action='withdraw' then
 if length(btrim(coalesce(p_disclosure,''))) not between 1 and 300 then raise exception 'Withdrawal evidence required';end if;
 update department_cases.outcome_review set revoked_at=statement_timestamp(),revocation_ref=btrim(p_disclosure) where snapshot_id=s.id and revoked_at is null;
 if not found then raise exception 'No current review';end if;
elsif p_action='approve' then
 p:=department_cases.outcome_observation(s.hq_case,s.window_end);
 if p is null or department_cases.outcome_digest(p) is distinct from s.digest or p_until is null or p_until<=now() or p_until>least(now()+interval '7 days',(s.window_end+8)::timestamp at time zone 'Asia/Manila') then raise exception 'Current exact evidence and bounded expiry required';end if;
 if length(btrim(coalesce(p_coverage,''))) not between 1 and 300 or length(btrim(coalesce(p_reconciliation,''))) not between 1 and 300 or length(btrim(coalesce(p_disclosure,''))) not between 1 and 300 then raise exception 'Independent coverage, reconciliation and disclosure evidence required';end if;
 insert into department_cases.outcome_review(snapshot_id,reviewer,coverage_ref,reconciliation_ref,disclosure_ref,valid_until) values(s.id,actor,btrim(p_coverage),btrim(p_reconciliation),btrim(p_disclosure),p_until);
else raise exception 'Invalid action';end if;
end $$;
revoke all on function public.department_outcome_workspace(uuid),public.department_prepare_outcome(uuid,text),public.department_review_outcome(uuid,text,text,text,text,text,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.department_outcome_workspace(uuid),public.department_prepare_outcome(uuid,text),public.department_review_outcome(uuid,text,text,text,text,text,timestamptz) to authenticated;
