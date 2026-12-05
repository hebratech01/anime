-- Routine refunds only: verified external completion, not permission to dispatch.
create function public.anime_xendit_refund_snapshot(p_actor uuid,p_refund uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('state',r.state,'charge',c.charge_ref,'amount_centavos',r.amount,'decided_at',r.decided_at,'charge_at',c.confirmed_at,'provider_ref',r.provider_ref)
 from anime_billing.refunds r
 join anime_billing.charges c on c.id=r.charge_id
 join anime_billing.routine_refund_proposal d on d.refund_id=r.id
 join anime_billing.routine_refund_review v on v.refund_id=r.id
 where r.id=p_refund and r.state in ('approved','confirmed')
 and c.provider='xendit' and c.currency='PHP' and c.amount=r.amount and r.amount=20000
 and r.reason in ('unused_future','duplicate') and d.reason=r.reason and d.amount=r.amount
 and v.approved and v.reviewer<>d.proposer and r.decision_ref='routine-plan:'||r.id::text
 and r.effective_at=v.reviewed_at and r.finance_ref=v.evidence_ref
 and p_actor<>d.proposer and commercial_work.allowed(p_actor,'finance')
$$;
create function public.anime_xendit_reconcile_refund(p_actor uuid,p_refund uuid,p_charge text,p_provider_refund text,p_amount bigint,p_confirmed_at timestamptz)
returns boolean language plpgsql security definer set search_path='' as $$
declare s jsonb;
begin
 perform 1 from anime_billing.refunds where id=p_refund for update;
 s:=public.anime_xendit_refund_snapshot(p_actor,p_refund);
 if s is null or p_charge is null or p_charge !~ '^py-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or p_provider_refund is null or p_provider_refund !~ '^rfd-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
 or p_charge is distinct from s->>'charge' or p_amount is distinct from (s->>'amount_centavos')::bigint then return false; end if;
 if s->>'state'='confirmed' then return p_provider_refund is not distinct from s->>'provider_ref'; end if;
 if p_confirmed_at is null or not isfinite(p_confirmed_at) or p_confirmed_at<greatest((s->>'decided_at')::timestamptz,(s->>'charge_at')::timestamptz) or p_confirmed_at>clock_timestamp() then return false;end if;
 perform public.anime_confirm_plan_refund(p_refund,'xendit',p_charge,p_provider_refund,p_amount,'PHP',p_confirmed_at,'xendit-v3-refund:'||p_provider_refund);
 return true;
end $$;
revoke all on function public.anime_xendit_refund_snapshot(uuid,uuid),public.anime_xendit_reconcile_refund(uuid,uuid,text,text,bigint,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.anime_xendit_refund_snapshot(uuid,uuid),public.anime_xendit_reconcile_refund(uuid,uuid,text,text,bigint,timestamptz) to service_role;
