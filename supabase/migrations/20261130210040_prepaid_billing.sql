create schema anime_billing;
revoke all on schema anime_billing from public,anon,authenticated,service_role;
create table anime_billing.purchases(
 id uuid primary key default gen_random_uuid(), subscriber uuid not null, request_key uuid not null, created_at timestamptz not null default statement_timestamp(),
 expected_start timestamptz not null, state text not null default 'pending' check(state in ('pending','paid','refund_due','closed')),
 confirmed_start timestamptz, confirmed_end timestamptz,
 period_id uuid unique references customer_catalog.paid_periods(id) on delete set null, unique(subscriber,request_key)
);
create table anime_billing.purchase_requests(
 subscriber uuid not null, request_key uuid not null, purchase_id uuid not null references anime_billing.purchases,
 primary key(subscriber,request_key)
);
alter table anime_billing.purchase_requests enable row level security;
create unique index anime_one_pending_purchase on anime_billing.purchases(subscriber) where state='pending';
create table anime_billing.charges(
 id uuid primary key default gen_random_uuid(), purchase_id uuid not null references anime_billing.purchases,
 provider text not null check(length(btrim(provider)) between 1 and 80), charge_ref text not null check(length(btrim(charge_ref)) between 1 and 250),
 amount bigint not null check(amount>0), currency text not null check(currency~'^[A-Z]{3}$'), confirmed_at timestamptz not null,
 verification_ref text not null check(btrim(verification_ref)<>''), applied boolean not null default false,
 unique(provider,charge_ref)
);
create unique index anime_one_applied_charge on anime_billing.charges(purchase_id) where applied;
create table anime_billing.refunds(
 id uuid primary key default gen_random_uuid(), charge_id uuid not null unique references anime_billing.charges,
 reason text not null check(reason in ('unused_future','duplicate','wrong_amount','ineligible','service_ended')),
 state text not null check(state in ('requested','approved','confirmed','declined')), amount bigint not null check(amount>0),
 created_at timestamptz not null default statement_timestamp(), decision_ref text, finance_ref text, effective_at timestamptz,
 decided_at timestamptz,provider_ref text,confirmation_ref text,confirmed_at timestamptz
);
create unique index anime_unique_provider_refund on anime_billing.refunds(provider_ref) where provider_ref is not null;
alter table anime_billing.purchases enable row level security;
alter table anime_billing.charges enable row level security;
alter table anime_billing.refunds enable row level security;

create function public.anime_begin_plan_purchase(p_actor uuid,p_request_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p anime_billing.purchases; starts timestamptz;
begin
 if p_actor is null or p_request_key is null or not anime_playback.is_subscriber(p_actor) then raise exception 'Subscription unavailable'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,300));
 select o.* into p from anime_billing.purchase_requests r join anime_billing.purchases o on o.id=r.purchase_id
 where r.subscriber=p_actor and r.request_key=p_request_key;
 if not found then
   select * into p from anime_billing.purchases where subscriber=p_actor and state='pending';
   if not found then
     if exists(select from customer_catalog.paid_periods where user_id=p_actor and activated_at>statement_timestamp() and least(ends_at,terminated_at)>activated_at)
       then raise exception 'A future paid period already exists'; end if;
     select greatest(statement_timestamp(),max(least(ends_at,terminated_at))) into starts from customer_catalog.paid_periods
       where user_id=p_actor and activated_at<=statement_timestamp() and least(ends_at,terminated_at)>statement_timestamp()
       having count(*)<=1;
     if starts is null then raise exception 'Paid history requires review'; end if;
     insert into anime_billing.purchases(subscriber,request_key,expected_start) values(p_actor,p_request_key,starts) returning * into p;
   end if;
   insert into anime_billing.purchase_requests values(p_actor,p_request_key,p.id);
 end if;
 return jsonb_build_object('purchase_id',p.id,'offer_id','anime:prepaid-php200-30d','amount_centavos',20000,'currency','PHP',
 'expected_start',p.expected_start,'expected_end',p.expected_start+interval '720 hours','state',p.state);
end $$;

create function public.anime_confirm_plan_charge(p_purchase uuid,p_provider text,p_charge text,p_amount bigint,p_currency text,p_confirmed_at timestamptz,p_verification_ref text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p anime_billing.purchases; c anime_billing.charges; starts timestamptz; period uuid; why text;
begin
 select * into strict p from anime_billing.purchases where id=p_purchase;
 perform pg_advisory_xact_lock(hashtextextended(p.subscriber::text,300));
 select * into strict p from anime_billing.purchases where id=p_purchase for update;
 if p_confirmed_at<date_trunc('second',p.created_at) or p_confirmed_at>clock_timestamp() then raise exception 'Invalid confirmation time'; end if;
 insert into anime_billing.charges(purchase_id,provider,charge_ref,amount,currency,confirmed_at,verification_ref)
 values(p.id,p_provider,p_charge,p_amount,p_currency,p_confirmed_at,p_verification_ref) on conflict(provider,charge_ref) do nothing returning * into c;
 if not found then
   select * into strict c from anime_billing.charges where provider=p_provider and charge_ref=p_charge;
   if (c.purchase_id,c.amount,c.currency,c.confirmed_at) is distinct from (p.id,p_amount,p_currency,p_confirmed_at)
     then raise exception 'Conflicting charge evidence'; end if;
   return jsonb_build_object('charge_id',c.id,'applied',c.applied,'period_id',case when c.applied then p.period_id end);
 end if;
 if p_amount<>20000 or p_currency<>'PHP' then why:='wrong_amount';
 elsif p.state='paid' then why:='duplicate';
 elsif p.state<>'pending' or not anime_playback.is_subscriber(p.subscriber) then why:='ineligible';
 else
   select greatest(p_confirmed_at,p.created_at,max(least(e.ends_at,e.terminated_at))) into starts from customer_catalog.paid_periods e where e.user_id=p.subscriber
     and e.activated_at<=p_confirmed_at and least(e.ends_at,e.terminated_at)>p_confirmed_at having count(*)<=1;
   if starts is null or exists(select from customer_catalog.paid_periods e where e.user_id=p.subscriber and
      least(e.ends_at,e.terminated_at)>e.activated_at and e.activated_at>p_confirmed_at)
   then why:='ineligible'; end if;
 end if;
 if why is null then
   insert into customer_catalog.paid_periods(user_id,payment_evidence_ref,activation_ref,activated_at,ends_at)
    values(p.subscriber,'charge:'||c.id,'purchase:'||p.id,starts,starts+interval '720 hours') returning id into period;
   update anime_billing.purchases set state='paid',period_id=period,confirmed_start=starts,confirmed_end=starts+interval '720 hours' where id=p.id;
   update anime_billing.charges set applied=true where id=c.id;
 else
   insert into anime_billing.refunds(charge_id,reason,state,amount) values(c.id,why,'requested',p_amount);
   if p.state='pending' and why='ineligible' then update anime_billing.purchases set state='refund_due' where id=p.id; end if;
 end if;
 return jsonb_build_object('charge_id',c.id,'applied',why is null,'period_id',period);
end $$;

create function public.anime_request_unused_refund(p_actor uuid,p_purchase uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare p anime_billing.purchases; c anime_billing.charges; refund_id uuid;
begin
 if not anime_playback.is_subscriber(p_actor) then raise exception 'Refund unavailable'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,300));
 select * into strict p from anime_billing.purchases where id=p_purchase and subscriber=p_actor and state='paid';
 select * into strict c from anime_billing.charges where purchase_id=p.id and applied;
 select id into refund_id from anime_billing.refunds where charge_id=c.id and reason='unused_future';
 if found then return refund_id; end if;
 if not exists(select from customer_catalog.paid_periods where id=p.period_id and activated_at>statement_timestamp() and terminated_at is null)
 then raise exception 'Paid period is no longer queued'; end if;
 insert into anime_billing.refunds(charge_id,reason,state,amount) values(c.id,'unused_future','requested',c.amount) returning id into refund_id;
 return refund_id;
end $$;

-- Trusted finance adapter independently verifies source approval, original charge and authority before calling.
create function public.anime_approve_plan_refund(p_charge uuid,p_reason text,p_effective_at timestamptz,p_decision_ref text,p_finance_ref text)
returns uuid language plpgsql security definer set search_path='' as $$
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
end $$;

create function public.anime_confirm_plan_refund(p_refund uuid,p_provider text,p_charge text,p_provider_refund text,p_amount bigint,p_currency text,p_confirmed_at timestamptz,p_verification_ref text)
returns void language plpgsql security definer set search_path='' as $$
declare r anime_billing.refunds;c anime_billing.charges;
begin
 select * into strict r from anime_billing.refunds where id=p_refund for update;
 select * into strict c from anime_billing.charges where id=r.charge_id;
 if (c.provider,c.charge_ref,c.currency,r.amount) is distinct from (p_provider,p_charge,p_currency,p_amount)
 or nullif(btrim(p_verification_ref),'') is null or nullif(btrim(p_provider_refund),'') is null or p_confirmed_at is null
 or p_confirmed_at<greatest(c.confirmed_at,r.decided_at) or p_confirmed_at>clock_timestamp() then raise exception 'Refund confirmation mismatch'; end if;
 if r.state='confirmed' then
   if (r.provider_ref,r.confirmed_at) is distinct from (p_provider_refund,p_confirmed_at) then raise exception 'Conflicting refund confirmation'; end if;
   return;
 end if;
 if r.state<>'approved' then raise exception 'Refund has no verified approval'; end if;
 update anime_billing.refunds set state='confirmed',provider_ref=p_provider_refund,confirmed_at=p_confirmed_at,confirmation_ref=p_verification_ref where id=r.id;
end $$;

create function public.anime_plan_receipts(p_actor uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('queued',(select min(e.activated_at) from customer_catalog.paid_periods e where e.user_id=p_actor and e.activated_at>statement_timestamp() and least(e.ends_at,e.terminated_at)>e.activated_at),
 'items',coalesce((select jsonb_agg(to_jsonb(receipt) order by created_at desc,purchase_id desc) from (
 select p.id purchase_id,p.created_at,p.state,p.expected_start,p.confirmed_start as activated_at,p.confirmed_end as ends_at,e.terminated_at,
 c.amount,c.currency,coalesce((select jsonb_agg(jsonb_build_object('reason',r.reason,'state',r.state,'amount',r.amount,'currency',rc.currency)
 order by r.created_at,r.id) from anime_billing.charges rc join anime_billing.refunds r on r.charge_id=rc.id where rc.purchase_id=p.id),'[]'::jsonb) refunds
 from anime_billing.purchases p left join customer_catalog.paid_periods e on e.id=p.period_id
 left join anime_billing.charges c on c.purchase_id=p.id and c.applied
 where p.subscriber=p_actor order by p.created_at desc,p.id desc limit 13 offset ((greatest(1,least(100000,p_page))-1)*12)
 ) receipt),'[]'::jsonb)) where anime_playback.is_subscriber(p_actor) and p_page between 1 and 100000
$$;
revoke all on function public.anime_begin_plan_purchase(uuid,uuid),public.anime_confirm_plan_charge(uuid,text,text,bigint,text,timestamptz,text),
 public.anime_request_unused_refund(uuid,uuid), public.anime_approve_plan_refund(uuid,text,timestamptz,text,text),
 public.anime_confirm_plan_refund(uuid,text,text,text,bigint,text,timestamptz,text), public.anime_plan_receipts(uuid,integer) from public,anon,authenticated;
grant execute on function public.anime_begin_plan_purchase(uuid,uuid),public.anime_confirm_plan_charge(uuid,text,text,bigint,text,timestamptz,text),
 public.anime_request_unused_refund(uuid,uuid), public.anime_approve_plan_refund(uuid,text,timestamptz,text,text),
 public.anime_confirm_plan_refund(uuid,text,text,text,bigint,text,timestamptz,text), public.anime_plan_receipts(uuid,integer) to service_role;

-- One row per selected Manila calendar period for the single prepaid offer.
create or replace function public.anime_subscription_activity(p_year integer, p_level text)
returns table(period_start date, new_accounts bigint, terminated_accounts bigint, closing_accounts bigint)
language sql stable security invoker set search_path = ''
as $$
  with parameters as (
    select make_date(p_year,1,1)::timestamp as first_day,
      case p_level when 'year' then interval '1 year' when 'quarter' then interval '3 months' when 'month' then interval '1 month' end as step
    where p_year between 2000 and 2100
  ), periods as (
    select d::date as label, d at time zone 'Asia/Manila' as lo,
      (d + step) at time zone 'Asia/Manila' as hi
    from parameters, lateral generate_series(first_day,first_day + interval '1 year - 1 day',step) d
    where d at time zone 'Asia/Manila' <= statement_timestamp()
  ), first_starts as (
    select user_id,min(activated_at) as started from customer_catalog.paid_periods where least(ends_at,terminated_at)>activated_at group by user_id
  )
  select label,
    (select count(*) from first_starts where started >= lo and started < hi and started <= statement_timestamp()),
    (select count(distinct user_id) from customer_catalog.paid_periods where terminated_at >= lo and terminated_at < hi
      and terminated_at > activated_at and terminated_at < ends_at and terminated_at <= statement_timestamp()),
    case when hi <= statement_timestamp() then (select count(distinct user_id) from customer_catalog.paid_periods
      where activated_at < hi and least(ends_at,coalesce(terminated_at,ends_at)) >= hi
        and least(ends_at,coalesce(terminated_at,ends_at)) > activated_at) end
  from periods
  where exists (select 1 from customer_catalog.paid_periods where activated_at <= statement_timestamp() and least(ends_at,terminated_at)>activated_at)
  order by label
$$;
revoke all on function public.anime_subscription_activity(integer,text) from public, anon, authenticated;
grant execute on function public.anime_subscription_activity(integer,text) to service_role;

alter table anime_billing.purchases add column closed_ref text;
create function public.anime_close_plan_purchase(p_purchase uuid,p_resolution_ref text) returns void
language plpgsql security definer set search_path='' as $$
declare p anime_billing.purchases;
begin
 if nullif(btrim(p_resolution_ref),'') is null then raise exception 'Verified provider resolution required'; end if;
 select * into strict p from anime_billing.purchases where id=p_purchase;
 perform pg_advisory_xact_lock(hashtextextended(p.subscriber::text,300));
 select * into strict p from anime_billing.purchases where id=p_purchase for update;
 if p.state='closed' and p.closed_ref=p_resolution_ref then return; end if;
 if p.state<>'pending' then raise exception 'Purchase is not pending'; end if;
 update anime_billing.purchases set state='closed',closed_ref=p_resolution_ref where id=p.id;
end $$;
revoke all on function public.anime_close_plan_purchase(uuid,text) from public,anon,authenticated;
grant execute on function public.anime_close_plan_purchase(uuid,text) to service_role;
