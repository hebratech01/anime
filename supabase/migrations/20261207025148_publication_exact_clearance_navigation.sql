CREATE OR REPLACE FUNCTION public.anime_release_queue(p_staff uuid, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(to_jsonb(x) order by priority,rights_end,id),'[]'::jsonb) from (
 select c.id,c.item_id,c.revision,c.title,c.season,c.episode,c.countries,c.rights_start,c.rights_end,l.visible_from,l.visible_until, c.duration_seconds, (select del.id from commercial_work.delivery del join commercial_work.request req on req.id=del.request_id join commercial_work.contract con on con.request_id=req.id join commercial_work.acceptance acc on acc.delivery_id=del.id where req.item_id=c.item_id and req.revision=c.revision and con.contract_ref=c.executed_contract_ref and acc.acceptance_ref=c.acceptance_ref and del.subject_ref=c.version_key order by del.id limit 1) as delivery_id,
 case when c.revoked_at is not null or l.withdrawn_at is not null then 'withdrawn'
 when least(c.rights_end,l.visible_until)<=statement_timestamp() then 'expired'
 when not anime_playback.approved_object(c) then 'media_unavailable' when d.listing is null then 'ready'
 when l.visible_from>statement_timestamp() then 'scheduled' else 'live' end as state,
 d.listing is not null and l.withdrawn_at is null and l.visible_until>statement_timestamp() as may_withdraw,
 case when d.listing is null and c.revoked_at is null and c.rights_end>statement_timestamp() then 0 else 1 end as priority
 from anime_playback.release_clearances c join supply_work.revisions r on (r.item_id,r.revision)=(c.item_id,c.revision) and r.state='submitted'
 left join anime_playback.release_decisions d on d.clearance=c.id left join customer_catalog.listings l on l.id=d.listing
 where exists(select from public.staff_roles where user_id=p_staff and role='dept_admin') and p_page between 1 and 100000
 order by priority,c.rights_end,c.id limit 26 offset ((greatest(1,least(100000,p_page))-1)*25)
 ) x
$function$
;;
