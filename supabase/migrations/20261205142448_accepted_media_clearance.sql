-- PENDING: validate in disposable, fully migrated DB before creating a numbered migration.
-- Existing private Storage object, accepted version and independently verified rights only.
-- No grants of authority, no storage upload, no provider transaction, no historic rewrite.
create table anime_playback.clearance_intake(
 clearance_id uuid primary key references anime_playback.release_clearances,
 delivery_id uuid not null unique references commercial_work.delivery,
 reviewer_id uuid not null references auth.users(id),
 recorded_at timestamptz not null default statement_timestamp()
);
alter table anime_playback.clearance_intake enable row level security;
revoke all on anime_playback.clearance_intake from public,anon,authenticated,service_role;

-- Eligibility is a current supplier and exact submitted source, not a new commitment.
-- A performed contract need not have an unexpired pre-contract approval or invitation.
create function anime_playback.clearance_source_current(p_item uuid,p_revision integer)
returns boolean language sql stable security invoker set search_path='' as $$
 select exists(select 1 from supply_work.items i
 join supply_work.revisions v on v.item_id=i.id and v.revision=i.head
 join public.supplier_applications a on a.id=i.application_id and a.user_id=i.owner_id
 join auth.users u on u.id=i.owner_id and u.email_confirmed_at is not null
 join supply_work.qualifications q on q.id=v.qualification_id and q.owner_id=i.owner_id
 and q.application_id=a.id and q.supplier_role=i.supplier_role
 where i.id=p_item and i.head=p_revision and v.state='submitted'
 and a.status='verified' and a.reviewed_at is not null and supply_work.active_role(i.owner_id)=i.supplier_role
 and i.supplier_role in ('licensor','prime_producer') and q.revoked_at is null
 and q.application_revision=a.updated_at)
$$;

create function public.anime_clearance_intake_queue(p_page integer,p_delivery uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid;
begin
 actor:=commercial_work.admin();
 if p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid page';end if;
 return jsonb_build_object('can_review',commercial_work.allowed(actor,'rights'),'rows',
 coalesce((select jsonb_agg(to_jsonb(z) order by accepted_at desc,delivery_id) from (
 select d.id as delivery_id,r.id as request_id,r.item_id,r.revision,r.stage,v.title,
 d.subject_ref as version_key,c.contract_ref,a.acceptance_ref,a.recorded_at as accepted_at,
 case when x.id is not null then 'cleared'
 when l.request_id is not null then 'renewal_review'
 when not anime_playback.clearance_source_current(r.item_id,r.revision) then 'source_hold'
 when commercial_work.cancellation_state(r.id) is not null then 'contract_hold'
 when r.stage='license' and (coalesce(v.fields->>'territories','') !~ '^ *[A-Z]{2}( *, *[A-Z]{2})* *$' or coalesce(v.fields->>'valid_from','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or coalesce(v.fields->>'valid_until','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') then 'scope_review'
 when actor in (r.requested_by,d.submitted_by) or not commercial_work.allowed(actor,'rights') then 'independent_review'
 else 'ready' end as state,
 x.id as clearance_id
 from commercial_work.delivery d
 join commercial_work.acceptance a on a.delivery_id=d.id and a.accepted_units=d.quantity and d.quantity=1
 join commercial_work.request r on r.id=d.request_id
 join commercial_work.contract c on c.request_id=r.id
 join supply_work.revisions v on v.item_id=r.item_id and v.revision=r.revision
 left join commercial_work.license_renewal l on l.request_id=r.id
 left join anime_playback.release_clearances x on x.item_id=r.item_id and x.revision=r.revision
 and x.executed_contract_ref=c.contract_ref and x.version_key=d.subject_ref and x.acceptance_ref=a.acceptance_ref
 where (p_delivery is null or d.id=p_delivery)
 and r.stage in ('license','commission')
 order by a.recorded_at desc,d.id limit 26 offset ((p_page-1)*25)
 ) z),'[]'::jsonb));
end $$;

create function public.anime_record_accepted_clearance(p_delivery uuid,p_title_key text,p_season integer,p_episode integer,
 p_path text,p_duration integer,p_countries text[],p_from timestamptz,p_until timestamptz,
 p_rights text,p_qc text,p_web text,p_service text,p_scope text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; d commercial_work.delivery; a commercial_work.acceptance; r commercial_work.request;
 c commercial_work.contract; i supply_work.items; v supply_work.revisions; obj storage.objects;
 result_id uuid; offered text[]; normalized text[]; key text; prior anime_playback.release_clearances;
begin
 actor:=commercial_work.admin();
 perform 1 from public.staff_roles where user_id=actor and role='dept_admin' for share;
 perform 1 from commercial_work.delegation where user_id=actor and scope='rights' for share;
 if not commercial_work.allowed(actor,'rights') then raise insufficient_privilege;end if;
 select * into strict d from commercial_work.delivery where id=p_delivery;
 select * into strict r from commercial_work.request where id=d.request_id for update;
 select * into strict c from commercial_work.contract where request_id=r.id for share;
 select * into strict a from commercial_work.acceptance where delivery_id=d.id for share;
 select * into strict i from supply_work.items where id=r.item_id;
 perform 1 from public.portal_accounts where user_id=i.owner_id for share;
 perform 1 from public.supplier_relationships where user_id=i.owner_id for share;
 perform 1 from public.supplier_applications where id=i.application_id for share;
 perform 1 from supply_work.items where id=i.id for share;
 select * into strict v from supply_work.revisions where item_id=i.id and revision=r.revision;
 perform 1 from supply_work.qualifications where id=v.qualification_id for share;
 if actor in (r.requested_by,i.owner_id,d.submitted_by) or a.accepted_units<>1 or d.quantity<>1
 or commercial_work.cancellation_state(r.id) is not null
 or not anime_playback.clearance_source_current(i.id,r.revision)
 or not ((r.stage='license' and i.supplier_role='licensor') or (r.stage='commission' and i.supplier_role='prime_producer'))
 then raise exception 'Independent current accepted media required';end if;
 -- Renewal and correction workflows retain their separate predecessor review.
 if exists(select 1 from commercial_work.license_renewal where request_id=r.id) then
  raise exception 'Use existing renewal clearance review';end if;
 if p_title_key is null or length(btrim(p_title_key)) not between 1 and 160
 or p_season is null or p_season not between 1 and 10000 or p_episode is null or p_episode not between 1 and 100000
 or p_path is null or length(p_path)>500 or p_path !~ '^[a-zA-Z0-9/_-]+[.]mp4$'
 or p_duration is null or p_duration not between 1 and 86400
 or p_countries is null or cardinality(p_countries) not between 1 and 100
 or exists(select 1 from unnest(p_countries) x where x is null or x !~ '^[A-Z]{2}$')
 or p_from is null or p_until is null or not isfinite(p_from) or not isfinite(p_until) or p_until<=greatest(p_from,statement_timestamp())
 or exists(select 1 from unnest(array[p_rights,p_qc,p_web,p_service,p_scope]) x where length(btrim(coalesce(x,''))) not between 1 and 300)
 then raise exception 'Invalid verified release evidence';end if;
 select array_agg(distinct x order by x) into normalized from unnest(p_countries) x;
 if cardinality(normalized)<>cardinality(p_countries) then raise exception 'Duplicate country';end if;
 if r.stage='license' then
  -- Only unambiguous country codes are supported by this normal lane.
  -- Free-text territories require separate reviewed operator intake, never assumed worldwide.
  if coalesce(v.fields->>'territories','') !~ '^ *[A-Z]{2}( *, *[A-Z]{2})* *$' or coalesce(v.fields->>'valid_from','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or coalesce(v.fields->>'valid_until','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Territory and rights dates need separate review';end if;
  offered:=regexp_split_to_array(btrim(v.fields->>'territories'),' *, *');
  if not normalized <@ offered
  or p_from < ((v.fields->>'valid_from')::date::timestamp at time zone 'Asia/Manila')
  or p_until > ((v.fields->>'valid_until')::date::timestamp at time zone 'Asia/Manila')
  then raise exception 'Rights window or countries exceed exact offer';end if;
 end if;
 key:=btrim(p_title_key);
 -- One title mapping per source item; don't silently relabel an existing title.
 perform pg_advisory_xact_lock(hashtextextended(i.id::text,9182));
 perform pg_advisory_xact_lock(hashtextextended('anime/title/'||key,9183));
 perform pg_advisory_xact_lock(hashtextextended('anime/media/'||p_path,9183));
 if exists(select 1 from anime_playback.release_clearances x where x.item_id=i.id and x.title_key<>key)
 then raise exception 'Existing source title mapping differs';end if;
 if exists(select 1 from anime_playback.release_clearances x where x.title_key=key and x.title<>v.title)
 then raise exception 'Existing title mapping requires reviewed correction';end if;
 -- Bind the exact active version returned by private Storage, not an arbitrary URL.
 select * into strict obj from storage.objects o where o.bucket_id='anime-licensed-media'
 and o.name=p_path and o.archived_at is null and not coalesce(o.is_delete_marker,false)
 and o.version is not null and o.metadata->>'mimetype'='video/mp4'
 and (o.metadata->>'size') ~ '^[1-9][0-9]*$' for share of o;
 if not exists(select 1 from storage.buckets b where b.id=obj.bucket_id and not b.public)
 then raise exception 'Private approved media required';end if;
 if exists(select 1 from anime_playback.release_clearances x where x.version_key=d.subject_ref or x.object_path=obj.name)
 then raise exception 'Version or media path already recorded; use existing review';end if;
 if exists(select 1 from anime_playback.release_clearances x where x.executed_contract_ref=c.contract_ref
 and x.title_key=key and x.season=p_season and x.episode=p_episode)
 then raise exception 'Episode already cleared for this contract';end if;
 -- Existing commercial_media_gate and renewal trigger remain in force.
 insert into anime_playback.release_clearances(item_id,revision,title_key,title,season,episode,version_key,object_id,object_version,
 object_path,duration_seconds,countries,rights_start,rights_end,executed_contract_ref,rights_ref,qc_ref,web_ref,service_ref,acceptance_ref,release_scope_ref)
 values(i.id,r.revision,key,v.title,p_season,p_episode,d.subject_ref,obj.id,obj.version,obj.name,p_duration,normalized,p_from,p_until,
 c.contract_ref,btrim(p_rights),btrim(p_qc),btrim(p_web),btrim(p_service),a.acceptance_ref,btrim(p_scope))
 returning id into result_id;
 insert into anime_playback.clearance_intake(clearance_id,delivery_id,reviewer_id) values(result_id,d.id,actor);
 return result_id;
end $$;
revoke all on function anime_playback.clearance_source_current(uuid,integer) from public,anon,authenticated,service_role;
revoke all on function public.anime_clearance_intake_queue(integer,uuid),
 public.anime_record_accepted_clearance(uuid,text,integer,integer,text,integer,text[],timestamptz,timestamptz,text,text,text,text,text)
 from public,anon,authenticated,service_role;
grant execute on function public.anime_clearance_intake_queue(integer,uuid),
 public.anime_record_accepted_clearance(uuid,text,integer,integer,text,integer,text[],timestamptz,timestamptz,text,text,text,text,text)
 to authenticated;
