create or replace function public.commercial_create(p_id uuid,p_item uuid,p_revision integer,p_stage text,p_budget uuid,p_amount bigint,p_quantity integer,p_exclusive boolean,p_scope text,p_until timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; i supply_work.items; v supply_work.revisions; b commercial_work.budget;begin
 actor:=commercial_work.admin();
 if p_id is null or p_amount is null or p_amount not between 1 and 100000000000 or p_quantity is null or p_quantity not between 1 and 1000000 or p_exclusive is null or p_until is null or p_until<=now() or p_until>now()+interval '30 days' or length(btrim(coalesce(p_scope,''))) not between 1 and 2000 then raise exception 'Invalid commitment';end if;
 select * into strict i from supply_work.items where id=p_item for update;
 if exists(select 1 from commercial_work.request r where r.item_id=p_item and r.stage=p_stage and exists(select 1 from commercial_work.review prior_review where prior_review.request_id=r.id and prior_review.kind in ('owner','routine'))) then raise exception 'Prior commitment requires reviewed amendment';end if;select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 select * into strict b from commercial_work.budget where id=p_budget for share;
 if not commercial_work.current_offer(p_item,p_revision) or i.owner_id=actor or b.revoked_at is not null or b.valid_until<p_until or b.ceiling<p_amount then raise exception 'Current offer and budget required';end if;
 if (i.supplier_role='licensor' and (p_stage is distinct from 'license' or (v.fields->>'valid_until')::date<=(now() at time zone 'Asia/Manila')::date)) or (i.supplier_role='prime_producer' and p_stage is distinct from 'commission') or p_amount is distinct from (v.fields->>'price_centavos')::bigint then raise exception 'Exact current offer price and stage required';end if;
 insert into commercial_work.request(id,item_id,revision,stage,budget_id,amount,quantity,exclusive,scope,requested_by,expires_at) values(p_id,p_item,p_revision,p_stage,p_budget,p_amount,p_quantity,p_exclusive,btrim(p_scope),actor,p_until);
 return p_id;end $$;
