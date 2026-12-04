-- Slice 9D: current rights monitoring, one row per immutable episode clearance.
create function public.anime_rights_workspace(p_window integer default 30,p_status text default 'attention',p_page integer default 1)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); observed timestamptz:=statement_timestamp(); result jsonb;
begin
 if p_window is null or p_window not in (7,30,60,90) or p_status is null or p_status not in ('attention','all','expiring','expired','revoked','future','active') or p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid rights filters';end if;
 with source as (
 select c.id,c.item_id,c.revision,c.title_key,c.title,c.season,c.episode,c.countries,c.rights_start,c.rights_end,c.revoked_at,
 d.listing,l.visible_from,l.visible_until,l.withdrawn_at,
 r.id as request_id,c.executed_contract_ref as contract_ref,
 case when c.revoked_at is not null then 'revoked' when c.rights_end<=observed then 'expired'
 when c.rights_start>observed then 'future'
 when c.rights_end<=observed+make_interval(days=>p_window) then 'expiring' else 'active' end as rights_status,
 case when c.revoked_at is not null or l.withdrawn_at is not null then 'withdrawn'
 when c.rights_end<=observed or l.visible_until<=observed then 'ended'
 when not anime_playback.approved_object(c) then 'media_unavailable'
 when d.listing is null then 'unscheduled' when l.visible_from>observed then 'scheduled'
 when c.rights_start>observed then 'not_started' else 'live_window' end as publication_status,
 case when d.listing is not null and l.withdrawn_at is null then least(c.rights_end,l.visible_until) end as publication_end,
 case when r.id is null then 'unlinked'
 when exists(select 1 from commercial_work.license_renewal n join commercial_work.contract nc on nc.request_id=n.request_id
 join commercial_work.request nr on nr.id=n.request_id
 join anime_playback.release_clearances a on a.item_id=nr.item_id and a.revision=nr.revision and a.executed_contract_ref=nc.contract_ref
 join anime_playback.release_decisions ad on ad.clearance=a.id join customer_catalog.listings al on al.id=ad.listing
 where n.predecessor_id=r.id and a.title_key=c.title_key and a.season=c.season and a.episode=c.episode
 and a.countries@>c.countries and c.countries@>a.countries and a.revoked_at is null and al.withdrawn_at is null
 and a.rights_start=c.rights_end and al.visible_from=c.rights_end
 and a.rights_end>greatest(c.rights_end,observed) and al.visible_until>greatest(c.rights_end,observed)
 and anime_playback.approved_object(a)) then 'successor_scheduled'
 when exists(select 1 from commercial_work.license_renewal n join commercial_work.contract nc on nc.request_id=n.request_id where n.predecessor_id=r.id) then 'contract_recorded'
 when exists(select 1 from commercial_work.license_renewal n where n.predecessor_id=r.id and commercial_work.cancellation_state(n.request_id) is distinct from 'cancelled') then 'commitment_open'
 when commercial_work.renewal_candidate(c.item_id,i.head,null)=r.id then 'offer_ready'
 else 'no_linked_renewal' end as renewal_status
 from anime_playback.release_clearances c
 join supply_work.items i on i.id=c.item_id
 left join anime_playback.release_decisions d on d.clearance=c.id
 left join customer_catalog.listings l on l.id=d.listing
 left join lateral (select q.id from commercial_work.request q join commercial_work.contract k on k.request_id=q.id where q.item_id=c.item_id and q.revision=c.revision and k.contract_ref=c.executed_contract_ref order by q.id limit 1) r on true
 ), classified as (
 select s.*, (s.rights_status in ('expiring','expired','revoked') or s.publication_status in ('media_unavailable','withdrawn') or (s.publication_end is not null and s.publication_end<=observed+make_interval(days=>p_window) and s.publication_end<s.rights_end)) as attention
 from source s
 ), totals as (
 select jsonb_build_object('total',count(*),'attention',count(*) filter(where attention),'expiring',count(*) filter(where rights_status='expiring'),'expired',count(*) filter(where rights_status='expired'),'revoked',count(*) filter(where rights_status='revoked'),'future',count(*) filter(where rights_status='future'),'active',count(*) filter(where rights_status='active'),'media_unavailable',count(*) filter(where publication_status='media_unavailable')) as summary from classified
 ), page_rows as (
 select * from classified where p_status='all' or (p_status='attention' and attention) or rights_status=p_status
 order by case when rights_status='expiring' then 0 when publication_status='media_unavailable' then 1 when rights_status='expired' then 2 when rights_status='revoked' then 3 else 4 end,rights_end,id limit 26 offset ((p_page-1)::bigint*25)
 )
 select jsonb_build_object('observed_at',observed,'window_days',p_window,'summary',totals.summary,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by case when x.rights_status='expiring' then 0 when x.publication_status='media_unavailable' then 1 when x.rights_status='expired' then 2 when x.rights_status='revoked' then 3 else 4 end,x.rights_end,x.id),'[]'::jsonb) from page_rows x)) into result from totals;
 return result;
end $$;
revoke all on function public.anime_rights_workspace(integer,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.anime_rights_workspace(integer,text,integer) to authenticated;
