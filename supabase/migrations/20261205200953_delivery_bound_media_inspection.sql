create table anime_playback.delivery_media(
 delivery_id uuid primary key references commercial_work.delivery,
 object_id uuid unique,
 object_version text,
 byte_count bigint,
 recorded_at timestamptz,
 check((object_id is null and object_version is null and byte_count is null and recorded_at is null) or
 (object_id is not null and object_version is not null and byte_count>0 and recorded_at is not null))
);
create table anime_playback.delivery_media_review(
 delivery_id uuid not null references anime_playback.delivery_media,
 actor uuid not null references auth.users,
 duration_seconds integer not null check(duration_seconds between 1 and 86400),
 evidence text not null check(length(btrim(evidence)) between 1 and 300),
 reviewed_at timestamptz not null default statement_timestamp(),
 primary key(delivery_id,actor)
);
alter table anime_playback.delivery_media enable row level security;
alter table anime_playback.delivery_media_review enable row level security;
revoke all on anime_playback.delivery_media,anime_playback.delivery_media_review from public,anon,authenticated,service_role;

create function anime_playback.delivery_path(p_id uuid) returns text language sql immutable set search_path='' as $$
 select 'deliveries/'||p_id::text||'.mp4'
$$;
create function anime_playback.delivery_media_current(p_id uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select exists(select 1 from anime_playback.delivery_media m join storage.objects o
 on o.id=m.object_id and o.version=m.object_version and o.name=anime_playback.delivery_path(m.delivery_id)
 join storage.buckets b on b.id=o.bucket_id and not b.public
 where m.delivery_id=p_id and o.bucket_id='anime-licensed-media' and o.archived_at is null and not coalesce(o.is_delete_marker,false)
 and o.metadata->>'mimetype'='video/mp4' and o.metadata->>'size'=m.byte_count::text)
$$;
create function anime_playback.delivery_upload_allowed(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from anime_playback.delivery_media m
 join commercial_work.delivery d on d.id=m.delivery_id
 join commercial_work.request r on r.id=d.request_id
 join commercial_work.contract c on c.request_id=r.id
 join supply_work.items i on i.id=r.item_id
 where p_path=anime_playback.delivery_path(d.id) and m.object_id is null
 and d.submitted_by=auth.uid() and i.owner_id=auth.uid()
 and anime_playback.clearance_source_current(r.item_id,r.revision)
 and commercial_work.cancellation_state(r.id) is null
 and not exists(select 1 from commercial_work.acceptance a where a.delivery_id=d.id)
 and not exists(select 1 from commercial_work.completion x where x.request_id=r.id))
$$;
revoke all on function anime_playback.delivery_path(uuid),anime_playback.delivery_media_current(uuid),anime_playback.delivery_upload_allowed(text) from public,anon,authenticated,service_role;
grant execute on function anime_playback.delivery_upload_allowed(text) to authenticated;
create policy anime_delivery_mp4_insert on storage.objects for insert to authenticated with check(
 bucket_id='anime-licensed-media' and anime_playback.delivery_upload_allowed(name)
);
-- New normal supplier submissions reserve exactly one immutable private upload path.
-- Existing renewal and historical operator intake remain unchanged.
create or replace function public.commercial_submit_delivery(p_id uuid,p_contract uuid,p_subject text,p_quantity integer,p_reference text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();q commercial_work.request;normal_lane boolean;
begin
 select r.* into strict q from commercial_work.request r join commercial_work.contract c on c.request_id=r.id where r.id=p_contract for update of r;
 if not exists(select 1 from supply_work.items i join auth.users u on u.id=i.owner_id where i.id=q.item_id and i.owner_id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor)=i.supplier_role) then raise insufficient_privilege;end if;
 if exists(select 1 from commercial_work.completion x where x.request_id=q.id) then raise exception 'Completed contract is immutable';end if;
 if p_quantity is null or p_quantity<1 or p_quantity+(select coalesce(sum(d.quantity),0) from commercial_work.delivery d where d.request_id=q.id)>q.quantity then raise exception 'Delivery exceeds contract scope';end if;
 normal_lane:=q.stage in ('license','commission') and not exists(select 1 from commercial_work.license_renewal x where x.request_id=q.id);
 if normal_lane and (p_quantity<>1 or commercial_work.cancellation_state(q.id) is not null or not anime_playback.clearance_source_current(q.item_id,q.revision)) then raise exception 'Current contracted episode required';end if;
 insert into commercial_work.delivery(id,request_id,subject_ref,quantity,delivery_ref,submitted_by) values(p_id,q.id,btrim(p_subject),p_quantity,btrim(p_reference),actor);
 if normal_lane then insert into anime_playback.delivery_media(delivery_id) values(p_id);end if;
end $$;

create function public.anime_delivery_media_status(p_delivery uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();d commercial_work.delivery;r commercial_work.request;i supply_work.items;
 m anime_playback.delivery_media;a commercial_work.acceptance;review anime_playback.delivery_media_review;
 supplier boolean;staff boolean;current_source boolean;active_file boolean;object_present boolean;
begin
 select * into d from commercial_work.delivery where id=p_delivery;
 if not found then return null;end if;
 select * into strict r from commercial_work.request where id=d.request_id;
 select * into strict i from supply_work.items where id=r.item_id;
 supplier:=actor=d.submitted_by and actor=i.owner_id and anime_playback.clearance_source_current(r.item_id,r.revision);
 staff:=actor not in (r.requested_by,i.owner_id,d.submitted_by) and (commercial_work.allowed(actor,'acceptance') or commercial_work.allowed(actor,'rights'));
 if not coalesce(supplier,false) and not coalesce(staff,false) then raise insufficient_privilege;end if;
 select * into m from anime_playback.delivery_media where delivery_id=d.id;
 if not found then return jsonb_build_object('state','legacy');end if;
 select * into a from commercial_work.acceptance where delivery_id=d.id;
 current_source:=anime_playback.clearance_source_current(r.item_id,r.revision) and commercial_work.cancellation_state(r.id) is null;
 active_file:=anime_playback.delivery_media_current(d.id);
 object_present:=exists(select 1 from storage.objects o where o.bucket_id='anime-licensed-media' and o.name=anime_playback.delivery_path(d.id) and o.archived_at is null and not coalesce(o.is_delete_marker,false));
 select * into review from anime_playback.delivery_media_review where delivery_id=d.id and anime_playback.delivery_media_review.actor=coalesce(a.actor,actor);
 return jsonb_build_object('state',case when not current_source then 'held' when m.object_id is not null and not active_file then 'changed'
 when active_file then 'attached' when object_present then 'uploaded' else 'awaiting_file' end,
 'can_upload',coalesce(supplier and current_source and a.delivery_id is null and m.object_id is null and not object_present,false),
 'can_attach',coalesce(supplier and current_source and a.delivery_id is null and m.object_id is null and object_present,false),
 'can_inspect',coalesce(staff and current_source and active_file,false),
 'can_review',coalesce(staff and current_source and active_file and a.delivery_id is null and commercial_work.allowed(actor,'acceptance') and review.delivery_id is null,false),
 'can_accept',coalesce(staff and current_source and active_file and a.delivery_id is null and commercial_work.allowed(actor,'acceptance') and review.delivery_id is not null,false),
 'bytes',m.byte_count,'path',anime_playback.delivery_path(d.id),'object_version',m.object_version,
 'review_duration',review.duration_seconds,'review_evidence',review.evidence);
end $$;

create function public.anime_attach_delivery_media(p_delivery uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare d commercial_work.delivery;r commercial_work.request;m anime_playback.delivery_media;o storage.objects;
begin
 select * into strict d from commercial_work.delivery where id=p_delivery;
 select * into strict r from commercial_work.request where id=d.request_id for update;
 select * into strict m from anime_playback.delivery_media where delivery_id=d.id for update;
 if m.object_id is not null then
  if d.submitted_by=auth.uid() and anime_playback.clearance_source_current(r.item_id,r.revision) and exists(select 1 from supply_work.items i where i.id=r.item_id and i.owner_id=auth.uid()) and anime_playback.delivery_media_current(d.id) then return true;end if;
  raise insufficient_privilege;
 end if;
 if not anime_playback.delivery_upload_allowed(anime_playback.delivery_path(d.id)) then raise insufficient_privilege;end if;
 select * into strict o from storage.objects where bucket_id='anime-licensed-media' and name=anime_playback.delivery_path(d.id)
 and archived_at is null and not coalesce(is_delete_marker,false) and owner_id=auth.uid()::text and version is not null
 and metadata->>'mimetype'='video/mp4' and metadata->>'size' ~ '^[1-9][0-9]{0,11}$' for share;
 if not exists(select 1 from storage.buckets b where b.id=o.bucket_id and not b.public) then raise exception 'Private media required';end if;
 update anime_playback.delivery_media set object_id=o.id,object_version=o.version,byte_count=(o.metadata->>'size')::bigint,recorded_at=statement_timestamp() where delivery_id=d.id;
 return true;
end $$;

create function public.anime_review_delivery_media(p_delivery uuid,p_duration integer,p_evidence text,p_version text)
returns boolean language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin();d commercial_work.delivery;r commercial_work.request;m anime_playback.delivery_media;
begin
 select * into strict d from commercial_work.delivery where id=p_delivery;
 select * into strict r from commercial_work.request where id=d.request_id for update;
 select * into strict m from anime_playback.delivery_media where delivery_id=d.id for share;
 perform 1 from public.staff_roles s where s.user_id=actor and s.role='dept_admin' for share;
 perform 1 from commercial_work.delegation s where s.user_id=actor and s.scope='acceptance' for share;
 if not commercial_work.allowed(actor,'acceptance') or actor in (r.requested_by,d.submitted_by)
 or not anime_playback.clearance_source_current(r.item_id,r.revision) or commercial_work.cancellation_state(r.id) is not null
 or exists(select 1 from commercial_work.acceptance a where a.delivery_id=d.id) then raise insufficient_privilege;end if;
 if p_duration is null or p_duration not between 1 and 86400 or length(btrim(coalesce(p_evidence,''))) not between 1 and 300
 or p_version is null or p_version is distinct from m.object_version or not anime_playback.delivery_media_current(d.id) then raise exception 'Exact current media inspection required';end if;
 perform 1 from storage.objects o where o.id=m.object_id and o.version=m.object_version for share;
 if not found or not anime_playback.delivery_media_current(d.id) then raise exception 'Media changed';end if;
 insert into anime_playback.delivery_media_review(delivery_id,actor,duration_seconds,evidence) values(d.id,actor,p_duration,btrim(p_evidence)) on conflict do nothing;
 return exists(select 1 from anime_playback.delivery_media_review x where x.delivery_id=d.id and x.actor=actor and x.duration_seconds=p_duration and x.evidence=btrim(p_evidence));
end $$;
create function anime_playback.guard_delivery_media_acceptance() returns trigger language plpgsql security invoker set search_path='' as $$
declare m anime_playback.delivery_media;
begin
 if new.accepted_units=0 then return new;end if;
 select * into m from anime_playback.delivery_media where delivery_id=new.delivery_id for share;
 if found then
  perform 1 from storage.objects o where o.id=m.object_id and o.version=m.object_version for share;
  if not found or not anime_playback.delivery_media_current(new.delivery_id) or not exists(select 1 from anime_playback.delivery_media_review x where x.delivery_id=new.delivery_id and x.actor=new.actor)
  then raise exception 'Accepting staff must inspect the exact attached media first';end if;
 end if;
 return new;
end $$;
create trigger delivery_media_acceptance_guard before insert on commercial_work.acceptance for each row execute function anime_playback.guard_delivery_media_acceptance();
create function anime_playback.guard_delivery_media_clearance() returns trigger language plpgsql security invoker set search_path='' as $$
declare m anime_playback.delivery_media;
begin
 select * into m from anime_playback.delivery_media where delivery_id=new.delivery_id for share;
 if found and (not anime_playback.delivery_media_current(new.delivery_id) or not exists(
 select 1 from anime_playback.release_clearances c join commercial_work.acceptance a on a.delivery_id=new.delivery_id
 join anime_playback.delivery_media_review x on x.delivery_id=a.delivery_id and x.actor=a.actor
 where c.id=new.clearance_id and c.object_id=m.object_id and c.object_version=m.object_version
 and c.object_path=anime_playback.delivery_path(new.delivery_id) and c.duration_seconds=x.duration_seconds))
 then raise exception 'Clearance must match the accepted exact media and inspected duration';end if;
 return new;
end $$;
create trigger delivery_media_clearance_guard before insert on anime_playback.clearance_intake for each row execute function anime_playback.guard_delivery_media_clearance();
revoke all on function anime_playback.guard_delivery_media_acceptance(),anime_playback.guard_delivery_media_clearance() from public,anon,authenticated,service_role;
revoke all on function public.anime_delivery_media_status(uuid),public.anime_attach_delivery_media(uuid),public.anime_review_delivery_media(uuid,integer,text,text) from public,anon,authenticated,service_role;
grant execute on function public.anime_delivery_media_status(uuid),public.anime_attach_delivery_media(uuid),public.anime_review_delivery_media(uuid,integer,text,text) to authenticated;

