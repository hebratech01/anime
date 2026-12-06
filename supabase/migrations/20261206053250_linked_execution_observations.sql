create function public.department_execution_observations(p_case uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare hi timestamptz:=date_trunc('day',statement_timestamp() at time zone 'Asia/Manila') at time zone 'Asia/Manila';
lo timestamptz:=hi-interval '30 days';
begin
perform commercial_work.admin();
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
revoke all on function public.department_execution_observations(uuid) from public,anon,authenticated,service_role;
grant execute on function public.department_execution_observations(uuid) to authenticated;