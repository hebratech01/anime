CREATE OR REPLACE FUNCTION public.anime_delivery_media_status(p_delivery uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare viewer_id uuid:=auth.uid();d commercial_work.delivery;r commercial_work.request;i supply_work.items;
 m anime_playback.delivery_media;a commercial_work.acceptance;review anime_playback.delivery_media_review;
 supplier boolean;staff boolean;current_source boolean;active_file boolean;object_present boolean;
begin
 select * into d from commercial_work.delivery where id=p_delivery;
 if not found then return null;end if;
 select * into strict r from commercial_work.request where id=d.request_id;
 select * into strict i from supply_work.items where id=r.item_id;
 supplier:=viewer_id=d.submitted_by and viewer_id=i.owner_id and anime_playback.clearance_source_current(r.item_id,r.revision);
 staff:=viewer_id not in (r.requested_by,i.owner_id,d.submitted_by) and (commercial_work.allowed(viewer_id,'acceptance') or commercial_work.allowed(viewer_id,'rights'));
 if not coalesce(supplier,false) and not coalesce(staff,false) then raise insufficient_privilege;end if;
 select * into m from anime_playback.delivery_media where delivery_id=d.id;
 if not found then return jsonb_build_object('state','legacy');end if;
 select * into a from commercial_work.acceptance where delivery_id=d.id;
 current_source:=anime_playback.clearance_source_current(r.item_id,r.revision) and commercial_work.cancellation_state(r.id) is null;
 active_file:=anime_playback.delivery_media_current(d.id);
 object_present:=exists(select 1 from storage.objects o where o.bucket_id='anime-licensed-media' and o.name=anime_playback.delivery_path(d.id) and o.archived_at is null and not coalesce(o.is_delete_marker,false));
 select * into review from anime_playback.delivery_media_review where delivery_id=d.id and anime_playback.delivery_media_review.actor=coalesce(a.actor,viewer_id);
 return jsonb_build_object('state',case when not current_source then 'held' when m.object_id is not null and not active_file then 'changed'
 when active_file then 'attached' when object_present then 'uploaded' else 'awaiting_file' end,
 'can_upload',coalesce(supplier and current_source and a.delivery_id is null and m.object_id is null and not object_present,false),
 'can_attach',coalesce(supplier and current_source and a.delivery_id is null and m.object_id is null and object_present,false),
 'can_inspect',coalesce(staff and current_source and active_file,false),
 'can_review',coalesce(staff and current_source and active_file and a.delivery_id is null and commercial_work.allowed(viewer_id,'acceptance') and review.delivery_id is null,false),
 'can_accept',coalesce(staff and current_source and active_file and a.delivery_id is null and commercial_work.allowed(viewer_id,'acceptance') and review.delivery_id is not null,false),
 'bytes',m.byte_count,'path',anime_playback.delivery_path(d.id),'object_version',m.object_version,
 'review_duration',review.duration_seconds,'review_evidence',review.evidence);
end $function$
;

CREATE OR REPLACE FUNCTION public.anime_review_delivery_media(p_delivery uuid, p_duration integer, p_evidence text, p_version text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare reviewer_id uuid:=commercial_work.admin();d commercial_work.delivery;r commercial_work.request;m anime_playback.delivery_media;
begin
 select * into strict d from commercial_work.delivery where id=p_delivery;
 select * into strict r from commercial_work.request where id=d.request_id for update;
 select * into strict m from anime_playback.delivery_media where delivery_id=d.id for share;
 perform 1 from public.staff_roles s where s.user_id=reviewer_id and s.role='dept_admin' for share;
 perform 1 from commercial_work.delegation s where s.user_id=reviewer_id and s.scope='acceptance' for share;
 if not commercial_work.allowed(reviewer_id,'acceptance') or reviewer_id in (r.requested_by,d.submitted_by)
 or not anime_playback.clearance_source_current(r.item_id,r.revision) or commercial_work.cancellation_state(r.id) is not null
 or exists(select 1 from commercial_work.acceptance a where a.delivery_id=d.id) then raise insufficient_privilege;end if;
 if p_duration is null or p_duration not between 1 and 86400 or length(btrim(coalesce(p_evidence,''))) not between 1 and 300
 or p_version is null or p_version is distinct from m.object_version or not anime_playback.delivery_media_current(d.id) then raise exception 'Exact current media inspection required';end if;
 perform 1 from storage.objects o where o.id=m.object_id and o.version=m.object_version for share;
 if not found or not anime_playback.delivery_media_current(d.id) then raise exception 'Media changed';end if;
 insert into anime_playback.delivery_media_review(delivery_id,actor,duration_seconds,evidence) values(d.id,reviewer_id,p_duration,btrim(p_evidence)) on conflict do nothing;
 return exists(select 1 from anime_playback.delivery_media_review x where x.delivery_id=d.id and x.actor=reviewer_id and x.duration_seconds=p_duration and x.evidence=btrim(p_evidence));
end $function$
;
alter table anime_playback.delivery_media add constraint delivery_media_complete_receipt check(object_id is null or (object_version is not null and length(object_version)>0 and byte_count is not null and byte_count>0 and recorded_at is not null));

