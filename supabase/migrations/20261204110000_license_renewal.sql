-- 9B: only same-scope, nonexclusive license renewal, never an extension of the old grant.
create table commercial_work.license_renewal(
 request_id uuid primary key references commercial_work.request(id),
 predecessor_id uuid not null references commercial_work.completion(request_id),
 term_from date not null, term_until date not null,
 check(request_id<>predecessor_id and term_from<term_until)
);
alter table commercial_work.license_renewal enable row level security;
revoke all on commercial_work.license_renewal from public,anon,authenticated,service_role;

create function commercial_work.renewal_candidate(p_item uuid,p_revision integer,p_self uuid)
returns uuid language plpgsql stable set search_path='' as $$
declare old commercial_work.request; old_terms jsonb; new_terms jsonb; first_day date; last_day date; k text; old_contract text;
begin
 if not exists(select 1 from supply_work.items i where i.id=p_item and i.supplier_role='licensor' and i.head=p_revision) or not commercial_work.current_offer(p_item,p_revision) then return null;end if;
 if exists(select 1 from commercial_work.request r where r.item_id=p_item and r.stage='license' and r.id is distinct from p_self
 and commercial_work.cancellation_state(r.id) is distinct from 'cancelled' and (r.exclusive or r.revision>=p_revision or not exists(select 1 from commercial_work.completion c where c.request_id=r.id))) then return null;end if;
 select r.* into old from commercial_work.request r where r.item_id=p_item and r.stage='license' and r.id is distinct from p_self and commercial_work.cancellation_state(r.id) is distinct from 'cancelled' order by r.revision desc,r.requested_at desc,r.id limit 1;
 if not found then return null;end if;
 select v.fields into old_terms from supply_work.revisions v where v.item_id=p_item and v.revision=old.revision;
 select v.fields into new_terms from supply_work.revisions v where v.item_id=p_item and v.revision=p_revision;
 foreach k in array array['namespace','external_id','season','episodes','language','territories','platform'] loop
 if jsonb_typeof(old_terms->k) is distinct from 'string' or btrim(old_terms->>k)='' or old_terms->k is distinct from new_terms->k then return null;end if;
 end loop;
 if coalesce(new_terms->>'valid_from','') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(new_terms->>'valid_until','') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(old_terms->>'valid_until','') !~ '^\d{4}-\d{2}-\d{2}$' then return null;end if;
 first_day:=(new_terms->>'valid_from')::date;last_day:=(new_terms->>'valid_until')::date;
 if last_day<=first_day or first_day<(old_terms->>'valid_until')::date or last_day<=(now() at time zone 'Asia/Manila')::date then return null;end if;
 if exists(select 1 from commercial_work.request r join commercial_work.contract c on c.request_id=r.id join anime_playback.release_clearances a on a.executed_contract_ref=c.contract_ref and a.item_id=r.item_id and a.revision=r.revision where r.item_id=p_item and r.stage='license' and r.id is distinct from p_self and a.rights_end>(first_day::timestamp at time zone 'Asia/Manila')) then return null;end if;
 select c.contract_ref into strict old_contract from commercial_work.contract c where c.request_id=old.id;
 -- Every original accepted episode must have a distinct clearance and stable episode identity.
 if (select count(*) from anime_playback.release_clearances a where a.item_id=p_item and a.revision=old.revision and a.executed_contract_ref=old_contract)<>old.quantity
 or (select count(distinct (a.title_key,a.season,a.episode)) from anime_playback.release_clearances a where a.item_id=p_item and a.revision=old.revision and a.executed_contract_ref=old_contract)<>old.quantity then return null;end if;
 return old.id;
exception when invalid_datetime_format or datetime_field_overflow then return null;
end $$;
revoke all on function commercial_work.renewal_candidate(uuid,integer,uuid) from public,anon,authenticated,service_role;

create or replace function commercial_work.prior_blocks(p_item uuid,p_revision integer,p_stage text,p_budget uuid,p_exclusive boolean,p_self uuid)
returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from commercial_work.request old where old.item_id=p_item and old.stage=p_stage and old.id is distinct from p_self and commercial_work.cancellation_state(old.id) is distinct from 'cancelled')
 and not exists(select 1 from commercial_work.license_renewal l join commercial_work.request r on r.id=l.request_id join commercial_work.request prior on prior.id=l.predecessor_id
 where l.request_id=p_self and r.item_id=p_item and r.revision=p_revision and r.budget_id=p_budget and p_stage='license' and not p_exclusive and not r.exclusive
 and r.quantity=prior.quantity and l.predecessor_id=commercial_work.renewal_candidate(p_item,p_revision,p_self))
$$;

create function public.commercial_create_license_renewal(p_id uuid,p_predecessor uuid,p_item uuid,p_revision integer,p_budget uuid,p_scope text,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; i supply_work.items; v supply_work.revisions; b commercial_work.budget; prior commercial_work.request; start_day date; end_day date; fee bigint; bound_scope text; used numeric;
begin
 actor:=commercial_work.admin();
 if p_id is null or p_predecessor is null or p_until is null or p_until<=now() or p_until>now()+interval '30 days' or length(btrim(coalesce(p_scope,''))) not between 1 and 1650 then raise exception 'Invalid renewal';end if;
 select * into strict i from supply_work.items where id=p_item for update;
 if i.owner_id=actor or commercial_work.renewal_candidate(p_item,p_revision,p_id) is distinct from p_predecessor then raise exception 'Exact completed predecessor and same-scope qualified offer required';end if;
 select * into strict prior from commercial_work.request where id=p_predecessor;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 select * into strict b from commercial_work.budget where id=p_budget for update;
 start_day:=(v.fields->>'valid_from')::date;end_day:=(v.fields->>'valid_until')::date;fee:=(v.fields->>'price_centavos')::bigint;
 select coalesce(sum(r.amount),0) into used from commercial_work.request r where r.budget_id=b.id and commercial_work.reserved(r.id);
 if start_day<(now() at time zone 'Asia/Manila')::date or b.revoked_at is not null or b.valid_until<p_until or fee is null or fee not between 1 and 100000000000 or used+fee>b.ceiling then raise exception 'Current term and sufficient authorized budget required';end if;
 bound_scope:='Renewal of commitment '||prior.id::text||'; same nonexclusive scope; Manila term ['||start_day::text||', '||end_day::text||'); '||btrim(p_scope);
 insert into commercial_work.request(id,item_id,revision,stage,budget_id,amount,quantity,exclusive,scope,requested_by,expires_at) values(p_id,p_item,p_revision,'license',p_budget,fee,prior.quantity,false,bound_scope,actor,p_until);
 insert into commercial_work.license_renewal values(p_id,p_predecessor,start_day,end_day);
 return p_id;
end $$;
revoke all on function public.commercial_create_license_renewal(uuid,uuid,uuid,integer,uuid,text,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.commercial_create_license_renewal(uuid,uuid,uuid,integer,uuid,text,timestamptz) to authenticated;

create function public.commercial_license_renewal_status()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin();
begin
 return jsonb_build_object('initial_offer_ids',(select coalesce(jsonb_agg(i.id),'[]'::jsonb) from supply_work.items i where commercial_work.current_offer(i.id,i.head) and i.owner_id<>actor and not exists(select 1 from commercial_work.request r where r.item_id=i.id and commercial_work.cancellation_state(r.id) is distinct from 'cancelled')),'options',(select coalesce(jsonb_agg(jsonb_build_object('item_id',i.id,'revision',v.revision,'title',v.title,'predecessor_id',r.id,'contract_ref',c.contract_ref,'old_until',prior.fields->>'valid_until','term_from',v.fields->>'valid_from','term_until',v.fields->>'valid_until','amount',(v.fields->>'price_centavos')::bigint,'quantity',r.quantity) order by v.title),'[]'::jsonb)
 from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head
 join commercial_work.request r on r.id=commercial_work.renewal_candidate(i.id,i.head,null)
 join commercial_work.contract c on c.request_id=r.id join supply_work.revisions prior on prior.item_id=i.id and prior.revision=r.revision
 where i.owner_id<>actor and (v.fields->>'valid_from')::date >= (now() at time zone 'Asia/Manila')::date),
 'history',(select coalesce(jsonb_agg(jsonb_build_object('request_id',l.request_id,'predecessor_id',l.predecessor_id,'contract_ref',c.contract_ref,'term_from',l.term_from,'term_until',l.term_until) order by r.requested_at desc),'[]'::jsonb) from commercial_work.license_renewal l join commercial_work.request r on r.id=l.request_id join commercial_work.contract c on c.request_id=l.predecessor_id));
end $$;
revoke all on function public.commercial_license_renewal_status() from public,anon,authenticated,service_role;
grant execute on function public.commercial_license_renewal_status() to authenticated;

-- Fresh media evidence must match the prior episode and territorial scope; old clearance never changes.
create function commercial_work.renewal_media_gate() returns trigger language plpgsql security definer set search_path='' as $$
declare l commercial_work.license_renewal; old_ref text;
begin
 select x.* into l from commercial_work.license_renewal x join commercial_work.contract c on c.request_id=x.request_id join commercial_work.request r on r.id=x.request_id
 where c.contract_ref=new.executed_contract_ref and r.item_id=new.item_id and r.revision=new.revision;
 if not found then return new;end if;
 select c.contract_ref into strict old_ref from commercial_work.contract c where c.request_id=l.predecessor_id;
 perform pg_advisory_xact_lock(hashtextextended(l.request_id::text,9181));
 if new.rights_start<(l.term_from::timestamp at time zone 'Asia/Manila') or new.rights_end>(l.term_until::timestamp at time zone 'Asia/Manila')
 or not exists(select 1 from anime_playback.release_clearances a where a.item_id=new.item_id and a.executed_contract_ref=old_ref and a.title_key=new.title_key and a.season=new.season and a.episode=new.episode and a.countries@>new.countries and new.countries@>a.countries)
 or exists(select 1 from anime_playback.release_clearances a where a.executed_contract_ref=new.executed_contract_ref and a.item_id=new.item_id and a.title_key=new.title_key and a.season=new.season and a.episode=new.episode)
 then raise exception 'Renewal clearance must match prior episode, countries and new term';end if;
 return new;
end $$;
revoke all on function commercial_work.renewal_media_gate() from public,anon,authenticated,service_role;
create trigger commercial_renewal_media_gate before insert on anime_playback.release_clearances for each row execute function commercial_work.renewal_media_gate();

-- Recheck renewal eligibility before displaying or recording an authorized contract.
CREATE OR REPLACE FUNCTION commercial_work.current_reviews(p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
 SET "TimeZone" TO 'UTC'
AS $function$
select case when commercial_work.cancellation_state(p_id) is not null then false when exists(select 1 from commercial_work.license_renewal l join commercial_work.request r on r.id=l.request_id where l.request_id=p_id and commercial_work.prior_blocks(r.item_id,r.revision,r.stage,r.budget_id,r.exclusive,r.id)) then false when commercial_work.final_kind(p_id)='owner' then
 exists(select 1 from owner_finance.decision d join commercial_work.review r on r.request_id=d.request_id and r.kind='owner' and r.actor=d.owner_id where d.request_id=p_id and d.approved and d.valid_until>now() and d.submission_digest=owner_finance.digest(owner_finance.packet(p_id)))
 else coalesce((select count(*)=3 and bool_and(commercial_work.allowed(v.actor,v.kind)) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance','routine')),false) end
$function$;
