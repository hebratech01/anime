create table anime_playback.release_clearances (
 id uuid primary key default gen_random_uuid(),item_id uuid not null,revision integer not null,
 foreign key(item_id,revision) references supply_work.revisions(item_id,revision),
 title_key text not null check(length(trim(title_key)) between 1 and 160),
 title text not null check(length(trim(title)) between 1 and 180),
 season integer not null check(season>0),episode integer not null check(episode>0),
 version_key text not null unique check(length(trim(version_key)) between 1 and 200),
 object_id uuid not null,object_version text not null check(btrim(object_version)<>''),
 object_path text not null check(object_path~'^[a-zA-Z0-9/_-]+[.]mp4$'),duration_seconds integer not null check(duration_seconds between 1 and 86400),
 countries text[] not null check(cardinality(countries)>0 and array_position(countries,null) is null and array_to_string(countries,',')~'^[A-Z]{2}(,[A-Z]{2})*$'),
 rights_start timestamptz not null,rights_end timestamptz not null check(rights_end>rights_start),
 executed_contract_ref text not null check(btrim(executed_contract_ref)<>''),rights_ref text not null check(btrim(rights_ref)<>''),
 qc_ref text not null check(btrim(qc_ref)<>''),web_ref text not null check(btrim(web_ref)<>''),service_ref text not null check(btrim(service_ref)<>''),
 acceptance_ref text not null check(btrim(acceptance_ref)<>''),release_scope_ref text not null check(btrim(release_scope_ref)<>''),
 cleared_at timestamptz not null default statement_timestamp(),revoked_at timestamptz
);
create table anime_playback.release_decisions (
 clearance uuid primary key references anime_playback.release_clearances,
 listing uuid not null unique references customer_catalog.listings,scheduled_by uuid not null,decided_at timestamptz not null default statement_timestamp(),
 withdrawn_by uuid, withdrawal_reason text check(withdrawal_reason in ('rights','media','service','replaced'))
);
alter table anime_playback.release_clearances enable row level security;
alter table anime_playback.release_decisions enable row level security;
revoke all on anime_playback.release_clearances,anime_playback.release_decisions from public,anon,authenticated,service_role;

create function anime_playback.approved_object(c anime_playback.release_clearances) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select from storage.objects o join storage.buckets b on b.id=o.bucket_id where b.id='anime-licensed-media' and not b.public
 and o.id=c.object_id and o.version=c.object_version and o.name=c.object_path and o.metadata->>'mimetype'='video/mp4'
 and (o.metadata->>'size') ~ '^[1-9][0-9]*$' and o.archived_at is null and not coalesce(o.is_delete_marker,false))
$$;

create function anime_playback.clearance_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if (to_jsonb(new)-'revoked_at') is distinct from (to_jsonb(old)-'revoked_at') or old.revoked_at is not null
 or new.revoked_at is null or new.revoked_at>statement_timestamp() then raise exception 'Create a new clearance for revised evidence'; end if;
 update customer_catalog.listings l set withdrawn_at=least(new.revoked_at,l.withdrawn_at)
 from anime_playback.release_decisions d where d.clearance=old.id and d.listing=l.id;
 return new;
end $$;
create trigger immutable_episode_clearance before update on anime_playback.release_clearances
 for each row execute function anime_playback.clearance_guard();

create function public.anime_release_queue(p_staff uuid,p_page integer)
returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(x) order by priority,rights_end,id),'[]'::jsonb) from (
 select c.id,c.item_id,c.revision,c.title,c.season,c.episode,c.countries,c.rights_start,c.rights_end,l.visible_from,l.visible_until,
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
$$;

create function public.anime_schedule_episode(p_staff uuid,p_clearance uuid,p_from timestamptz,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare c anime_playback.release_clearances;d anime_playback.release_decisions;existing customer_catalog.listings;starts timestamptz;ends timestamptz;
begin
 if not exists(select from public.staff_roles where user_id=p_staff and role='dept_admin') then raise exception 'Access denied'; end if;
 select * into strict c from anime_playback.release_clearances where id=p_clearance for update;
 if c.revoked_at is not null or c.rights_end<=statement_timestamp() or not anime_playback.approved_object(c)
 then raise exception 'Clearance unavailable'; end if;
 if not exists(select from supply_work.revisions r join supply_work.items i on i.id=r.item_id
 where (r.item_id,r.revision)=(c.item_id,c.revision) and r.state='submitted' and i.head=c.revision and i.owner_id<>p_staff
   and supply_work.active_role(i.owner_id)=i.supplier_role
   and exists(select 1 from public.supplier_applications a where a.id=i.application_id and a.user_id=i.owner_id and a.status='verified' and a.reviewed_at is not null) for share of i) then raise exception 'Submitted version unavailable'; end if;
 select * into d from anime_playback.release_decisions where clearance=c.id;
 if found then
   select * into strict existing from customer_catalog.listings where id=d.listing;
   if existing.withdrawn_at is null and (p_from is null or existing.visible_from=p_from)
   and existing.visible_until=coalesce(p_until,c.rights_end) then return d.listing; end if;
   raise exception 'A different publication decision already exists';
 end if;
 starts:=coalesce(p_from,greatest(statement_timestamp(),c.rights_start)); ends:=coalesce(p_until,c.rights_end);
 if starts<c.rights_start or ends>c.rights_end or starts>=ends or ends<=statement_timestamp() or
   (p_from is not null and starts<date_trunc('minute',statement_timestamp())) then raise exception 'Invalid release window'; end if;
 perform pg_advisory_xact_lock(hashtextextended(jsonb_build_array(c.title_key,c.season,c.episode)::text,1202));
 if exists(select from customer_catalog.listings l where l.title_key=c.title_key and l.season_number=c.season and l.episode_number=c.episode
   and l.visible_from<ends and least(l.visible_until,l.withdrawn_at,'infinity'::timestamptz)>greatest(starts,l.visible_from))
 then raise exception 'Overlapping episode window'; end if;
 insert into customer_catalog.listings(source_key,title,title_key,season_number,episode_number,grant_ref,media_validation_ref,publication_ref,visible_from,visible_until)
 values('clearance:'||c.id,c.title,c.title_key,c.season,c.episode,c.rights_ref,c.qc_ref,c.release_scope_ref,starts,ends) returning id into d.listing;
 insert into anime_playback.media(listing_id,version_key,object_path,countries,duration_seconds,platform_clearance_ref,service_ready_ref)
 values(d.listing,c.version_key,c.object_path,c.countries,c.duration_seconds,c.web_ref,c.service_ref);
 insert into anime_playback.release_decisions(clearance,listing,scheduled_by) values(c.id,d.listing,p_staff);
 return d.listing;
end $$;
create function public.anime_withdraw_episode(p_staff uuid,p_clearance uuid,p_reason text)
returns void language plpgsql security definer set search_path='' as $$
declare d anime_playback.release_decisions;
begin
 if not exists(select from public.staff_roles where user_id=p_staff and role='dept_admin') or p_reason not in ('rights','media','service','replaced') or p_reason is null
 then raise exception 'Invalid decision'; end if;
 perform 1 from anime_playback.release_clearances where id=p_clearance for update;
 select * into strict d from anime_playback.release_decisions where clearance=p_clearance for update;
 if d.withdrawn_by is not null then
   if d.withdrawal_reason=p_reason then return; end if; raise exception 'Withdrawal already recorded';
 end if;
 update customer_catalog.listings set withdrawn_at=least(statement_timestamp(),withdrawn_at) where id=d.listing;
 update anime_playback.release_decisions set withdrawn_by=p_staff,withdrawal_reason=p_reason where clearance=p_clearance;
end $$;

-- Pre-existing releases retain their original authorization rules. New governed releases also bind the exact Storage object version.
create function anime_playback.release_deliverable(p_listing uuid) returns boolean language sql stable security definer set search_path='' as $$
 select not exists(select from anime_playback.release_decisions d join anime_playback.release_clearances c on c.id=d.clearance
 where d.listing=p_listing and (c.revoked_at is not null or statement_timestamp()<c.rights_start
 or statement_timestamp()>=c.rights_end or not anime_playback.approved_object(c)))
$$;
alter function public.anime_open_episode(uuid,uuid,text) set schema anime_playback;
alter function public.anime_delivery_path(uuid,uuid,text) set schema anime_playback;
create function public.anime_open_episode(p_actor uuid,p_listing uuid,p_country text)
returns table(authorization uuid,path text,expires timestamptz) language plpgsql security definer set search_path='' as $$
begin
 if anime_playback.release_deliverable(p_listing) then
   return query select * from anime_playback.anime_open_episode(p_actor,p_listing,p_country);
 end if;
end $$;
create function public.anime_delivery_path(p_actor uuid,p_authorization uuid,p_country text)
returns text language sql stable security definer set search_path='' as $$
 select anime_playback.anime_delivery_path(p_actor,p_authorization,p_country)
 from anime_playback.authorizations g where g.id=p_authorization and g.subscriber=p_actor and anime_playback.release_deliverable(g.listing_id)
$$;
revoke all on function anime_playback.approved_object(anime_playback.release_clearances),anime_playback.clearance_guard(),anime_playback.release_deliverable(uuid),
 anime_playback.anime_open_episode(uuid,uuid,text),anime_playback.anime_delivery_path(uuid,uuid,text) from public,anon,authenticated,service_role;
revoke all on function public.anime_release_queue(uuid,integer),public.anime_schedule_episode(uuid,uuid,timestamptz,timestamptz),
 public.anime_withdraw_episode(uuid,uuid,text),public.anime_open_episode(uuid,uuid,text),public.anime_delivery_path(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.anime_release_queue(uuid,integer),public.anime_schedule_episode(uuid,uuid,timestamptz,timestamptz),
 public.anime_withdraw_episode(uuid,uuid,text),public.anime_open_episode(uuid,uuid,text),public.anime_delivery_path(uuid,uuid,text) to service_role;
