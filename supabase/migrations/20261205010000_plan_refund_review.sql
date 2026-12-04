-- Slice 10D: existing customer refund request + independent staff review.
create table anime_billing.routine_refund_proposal(
 refund_id uuid primary key references anime_billing.refunds(id), proposer uuid not null references auth.users(id),
 reason text not null check(reason in ('unused_future','duplicate')), amount bigint not null check(amount between 1 and 200000),
 evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 200), created_at timestamptz not null default clock_timestamp()
);
create table anime_billing.routine_refund_review(
 refund_id uuid primary key references anime_billing.routine_refund_proposal(refund_id), reviewer uuid not null references auth.users(id),
 approved boolean not null, evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 200), reviewed_at timestamptz not null
);
alter table anime_billing.routine_refund_proposal enable row level security;
alter table anime_billing.routine_refund_review enable row level security;
revoke all on anime_billing.routine_refund_proposal,anime_billing.routine_refund_review from public,anon,authenticated,service_role;
create function anime_billing.routine_refund_eligible(p_id uuid)
returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from anime_billing.refunds r join anime_billing.charges c on c.id=r.charge_id
 join anime_billing.purchases p on p.id=c.purchase_id
 left join customer_catalog.paid_periods e on e.id=p.period_id
 where r.id=p_id and r.state='requested' and r.amount=c.amount and c.currency='PHP' and c.amount=20000 and p.state='paid'
 and ((r.reason='unused_future' and c.applied and e.user_id=p.subscriber and e.activated_at>clock_timestamp() and e.terminated_at is null)
 or (r.reason='duplicate' and not c.applied and exists(select 1 from anime_billing.charges orig where orig.purchase_id=p.id and orig.applied and orig.amount=c.amount and orig.currency=c.currency)
 and (select count(*) from anime_billing.charges x where x.purchase_id=p.id)=2
 and not exists(select 1 from anime_billing.refunds rr join anime_billing.charges cc on cc.id=rr.charge_id where cc.purchase_id=p.id and rr.id<>r.id))))
$$;
revoke all on function anime_billing.routine_refund_eligible(uuid) from public,anon,authenticated,service_role;
create function public.anime_propose_routine_refund(p_refund uuid,p_evidence text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); r anime_billing.refunds; subscriber_id uuid;
begin
 if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 if p_evidence is null or length(btrim(p_evidence)) not between 1 and 200 then raise exception 'Evidence required';end if;
 select p.subscriber into strict subscriber_id from anime_billing.refunds source join anime_billing.charges c on c.id=source.charge_id join anime_billing.purchases p on p.id=c.purchase_id where source.id=p_refund;
 perform pg_advisory_xact_lock(hashtextextended(subscriber_id::text,300));
 select * into strict r from anime_billing.refunds where id=p_refund for update;
 if not anime_billing.routine_refund_eligible(p_refund) then raise exception 'Not an eligible routine plan refund';end if;
 insert into anime_billing.routine_refund_proposal(refund_id,proposer,reason,amount,evidence_ref) values(r.id,actor,r.reason,r.amount,btrim(p_evidence));
end $$;
revoke all on function public.anime_propose_routine_refund(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.anime_propose_routine_refund(uuid,text) to authenticated;
create function public.anime_review_routine_refund(p_refund uuid,p_approved boolean,p_evidence text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); d anime_billing.routine_refund_proposal; r anime_billing.refunds; subscriber_id uuid; reviewed timestamptz;
begin
 if not commercial_work.allowed(actor,'finance') then raise insufficient_privilege;end if;
 if p_approved is null or p_evidence is null or length(btrim(p_evidence)) not between 1 and 200 then raise exception 'Review evidence required';end if;
 select p.subscriber into strict subscriber_id from anime_billing.refunds source join anime_billing.charges c on c.id=source.charge_id join anime_billing.purchases p on p.id=c.purchase_id where source.id=p_refund;
 perform pg_advisory_xact_lock(hashtextextended(subscriber_id::text,300));
 select * into strict r from anime_billing.refunds where id=p_refund for update;
 select * into strict d from anime_billing.routine_refund_proposal where refund_id=p_refund for update;
 if d.proposer=actor or r.state<>'requested' or (p_approved and (not commercial_work.allowed(d.proposer,'payment') or (d.reason,d.amount) is distinct from (r.reason,r.amount) or not anime_billing.routine_refund_eligible(p_refund))) then raise exception 'Independent current finance review required';end if;
 reviewed:=clock_timestamp();
 insert into anime_billing.routine_refund_review values(p_refund,actor,p_approved,btrim(p_evidence),reviewed);
 if p_approved then
  perform public.anime_approve_plan_refund(r.charge_id,r.reason,reviewed,'routine-plan:'||r.id::text,btrim(p_evidence));
 else
  update anime_billing.refunds set state='declined',decision_ref='routine-plan:'||r.id::text,finance_ref=btrim(p_evidence),decided_at=reviewed where id=r.id;
 end if;
end $$;
revoke all on function public.anime_review_routine_refund(uuid,boolean,text) from public,anon,authenticated,service_role;
grant execute on function public.anime_review_routine_refund(uuid,boolean,text) to authenticated;
CREATE OR REPLACE FUNCTION public.anime_approve_plan_refund(p_charge uuid, p_reason text, p_effective_at timestamp with time zone, p_decision_ref text, p_finance_ref text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p anime_billing.purchases; c anime_billing.charges; r anime_billing.refunds; e customer_catalog.paid_periods; amount_due bigint;
begin
 if nullif(btrim(p_decision_ref),'') is null or nullif(btrim(p_finance_ref),'') is null or p_effective_at is null
 or p_effective_at>clock_timestamp() then raise exception 'Independent approval and finance evidence required'; end if;
 select * into strict c from anime_billing.charges where id=p_charge;
 select * into strict p from anime_billing.purchases where id=c.purchase_id;
 perform pg_advisory_xact_lock(hashtextextended(p.subscriber::text,300));
 select * into r from anime_billing.refunds where charge_id=c.id for update;
 if found and r.state in ('approved','confirmed') then
   if (r.reason,r.effective_at,r.decision_ref,r.finance_ref) is distinct from (p_reason,p_effective_at,p_decision_ref,p_finance_ref)
   then raise exception 'Conflicting refund approval'; end if;
   return r.id;
 end if;
 if p_reason in ('unused_future','duplicate') and not exists(select 1 from anime_billing.routine_refund_review v join anime_billing.routine_refund_proposal d on d.refund_id=v.refund_id where d.refund_id=r.id and v.approved and d.amount=r.amount and d.reason=p_reason and v.reviewed_at=p_effective_at and p_decision_ref='routine-plan:'||d.refund_id::text and p_finance_ref=v.evidence_ref and anime_billing.routine_refund_eligible(r.id)) then raise exception 'Exact independent routine refund decision required';end if;
 if p_effective_at<c.confirmed_at then raise exception 'Invalid effective time'; end if;
 if p_reason='service_ended' and c.applied then
   select * into strict e from customer_catalog.paid_periods where id=p.period_id for update;
   if e.terminated_at is not null or p_effective_at>=e.ends_at then raise exception 'No refundable service remains'; end if;
   amount_due:=round(c.amount*extract(epoch from(e.ends_at-greatest(e.activated_at,p_effective_at)))/2592000)::bigint;
   if amount_due<=0 or (r.id is not null and r.reason<>'service_ended') then raise exception 'No payable adjustment or conflicting request'; end if;
   update customer_catalog.paid_periods set terminated_at=greatest(e.activated_at,p_effective_at) where id=e.id;
 elsif r.id is not null and r.state='requested' and r.reason=p_reason then
   amount_due:=r.amount;
   if p_reason='unused_future' then
     update customer_catalog.paid_periods set terminated_at=activated_at where id=p.period_id and activated_at>clock_timestamp() and terminated_at is null;
     if not found then raise exception 'Period requires finance review'; end if;
   elsif c.applied then raise exception 'Applied charge requires verified service adjustment'; end if;
 else raise exception 'Refund is not eligible'; end if;
 insert into anime_billing.refunds(charge_id,reason,state,amount,decision_ref,finance_ref,effective_at,decided_at)
 values(c.id,p_reason,'approved',amount_due,p_decision_ref,p_finance_ref,p_effective_at,statement_timestamp())
 on conflict(charge_id) do update set state='approved',decision_ref=excluded.decision_ref,finance_ref=excluded.finance_ref,effective_at=excluded.effective_at,
 decided_at=excluded.decided_at returning id into r.id;
 return r.id;
end $function$;

create function public.anime_refund_workspace(p_view text default 'requested',p_page integer default 1)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); result jsonb; may_propose boolean:=commercial_work.allowed(actor,'payment'); may_review boolean:=commercial_work.allowed(actor,'finance');
begin
 if p_view is null or p_view not in ('requested','approved','history') or p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid refund filters';end if;
 with counts as (select jsonb_build_object('requested',count(*) filter(where state='requested'),'approved',count(*) filter(where state='approved'),'history',count(*) filter(where state in ('confirmed','declined'))) summary from anime_billing.refunds),
 page_rows as (
 select r.id,r.reason,r.state,r.amount::text amount,r.created_at,r.decided_at,r.confirmed_at,p.id purchase_id,c.currency,c.provider,c.charge_ref,c.confirmed_at charge_at,c.applied,e.activated_at,e.ends_at,e.terminated_at,
 d.evidence_ref proposal_evidence,v.evidence_ref review_evidence,r.decision_ref,r.provider_ref,
 anime_billing.routine_refund_eligible(r.id) eligible,
 (d.refund_id is null and may_propose and anime_billing.routine_refund_eligible(r.id)) can_propose,
 (d.refund_id is not null and v.refund_id is null and r.state='requested' and d.proposer<>actor and may_review) can_review,
 (d.refund_id is not null and commercial_work.allowed(d.proposer,'payment') and anime_billing.routine_refund_eligible(r.id)) can_approve
 from anime_billing.refunds r join anime_billing.charges c on c.id=r.charge_id join anime_billing.purchases p on p.id=c.purchase_id left join customer_catalog.paid_periods e on e.id=p.period_id
 left join anime_billing.routine_refund_proposal d on d.refund_id=r.id left join anime_billing.routine_refund_review v on v.refund_id=r.id
 where r.state=p_view or (p_view='history' and r.state in ('confirmed','declined')) order by r.created_at desc,r.id limit 26 offset ((p_page-1)::bigint*25))
 select jsonb_build_object('summary',counts.summary,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]') from page_rows x)) into result from counts;
 return result;
end $$;
revoke all on function public.anime_refund_workspace(text,integer) from public,anon,authenticated,service_role;
grant execute on function public.anime_refund_workspace(text,integer) to authenticated;
