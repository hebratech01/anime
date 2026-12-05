-- Slice 12C: customer home summary. All counters belong exclusively to the authenticated customer.
create function public.anime_customer_overview()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is null or not exists(select 1 from auth.users u join public.portal_accounts a on a.user_id=u.id where u.id=actor and u.email_confirmed_at is not null and a.account_type='subscriber' and a.status='active') or exists(select 1 from public.staff_roles where user_id=actor) then raise insufficient_privilege;end if;
 return jsonb_build_object('observed_at',statement_timestamp(),'active_periods',(select count(*) from customer_catalog.paid_periods where user_id=actor and activated_at<=statement_timestamp() and ends_at>statement_timestamp() and (terminated_at is null or terminated_at>statement_timestamp())),
 'queued_periods',(select count(*) from customer_catalog.paid_periods where user_id=actor and activated_at>statement_timestamp() and (terminated_at is null or terminated_at>activated_at)),
 'pending_refunds',(select count(*) from anime_billing.refunds r join anime_billing.charges c on c.id=r.charge_id join anime_billing.purchases p on p.id=c.purchase_id where p.subscriber=actor and r.state in ('requested','approved')),
 'orders',(select count(*) from anime_billing.purchases where subscriber=actor));
end $$;
revoke all on function public.anime_customer_overview() from public,anon,authenticated,service_role;
grant execute on function public.anime_customer_overview() to authenticated;
