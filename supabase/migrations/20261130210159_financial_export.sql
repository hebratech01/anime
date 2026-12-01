-- Monthly release is separately approved for the precise source digest.
create table department_transport.finance_release (
  month date not null check (extract(day from month)=1),
  revision integer not null check (revision>0),
  through_time timestamptz not null,
  digest text not null check (digest ~ '^[a-f0-9]{64}$'),
  reconciliation_ref text not null check(btrim(reconciliation_ref)<>''),
  disclosure_ref text not null check(btrim(disclosure_ref)<>''),
  approved_from timestamptz not null,
  expires_at timestamptz not null check(expires_at>approved_from),
  revoked_at timestamptz,
  primary key(month,revision)
);
alter table department_transport.finance_release enable row level security;
revoke all on department_transport.finance_release from public,anon,authenticated,service_role;

create function department_transport.finance_month_candidate(p_month date,p_revision integer,p_through timestamptz)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare
  starts timestamptz:=p_month::timestamp at time zone 'Asia/Manila';
  ends timestamptz:=(p_month+interval '1 month') at time zone 'Asia/Manila';
  protected boolean;
  body jsonb;
begin
  if p_month is null or extract(day from p_month)<>1 or coalesce(p_revision,0)<1
    or p_through is null or p_through<ends or p_through>statement_timestamp()
    or ((p_month+interval '25 months') at time zone 'Asia/Manila')<=statement_timestamp() then return null; end if;


    with access_periods as (
      select p.subscriber,e.activated_at,least(e.ends_at,e.terminated_at) as provided_until,c.amount
      from anime_billing.purchases p join customer_catalog.paid_periods e on e.id=p.period_id
      join anime_billing.charges c on c.purchase_id=p.id and c.applied and c.currency='PHP'
      where e.activated_at<ends and least(e.ends_at,e.terminated_at)>starts
        and least(e.ends_at,e.terminated_at)>e.activated_at
    ), totals as (
      select count(distinct subscriber) contributors,count(*) filter(where activated_at>=starts) paid_period_starts,
        count(distinct subscriber) filter(where provided_until>=ends) month_end_active,
        coalesce(sum(
          round(amount*extract(epoch from (least(ends,provided_until)-activated_at))/2592000)
          - round(amount*extract(epoch from (greatest(starts,activated_at)-activated_at))/2592000)
        ),0) recognized_plan_revenue_centavos
      from access_periods
    )
    select (contributors between 1 and 9)
        or (paid_period_starts between 1 and 9) or (month_end_active between 1 and 9),
      case when contributors=0 then '[]'::jsonb else
        jsonb_build_array(to_jsonb(t)-'contributors'||jsonb_build_object('offer_id','anime:prepaid-php200-30d')) end
    into protected,body from totals t;

  return jsonb_build_object('dataset','anime_subscriptions_monthly','version',1,
    'month',to_char(p_month,'YYYY-MM-DD'),'revision',p_revision,
    'through_time',to_char(p_through at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'coverage',case when protected then 'withheld' when body='[]'::jsonb then 'no_data' else 'released' end,
    'rows',case when protected then '[]'::jsonb else body end);
end $$;

create function department_transport.approved_finance_month(p_month date, p_revision int,p_digest text)
returns jsonb language sql stable security invoker set search_path='' as $$
  with latest as (
    select * from department_transport.finance_release
    where month=p_month order by revision desc limit 1
  ), selected as materialized (
    select department_transport.finance_month_candidate(month,revision,through_time) packet
    from latest where revision=p_revision and digest=p_digest and revoked_at is null
      and now()>=approved_from and now()<expires_at
  )
  select packet from selected
  where encode(sha256(convert_to(packet::text,'UTF8')),'hex')=p_digest
$$;
revoke all on function department_transport.finance_month_candidate(date,int,timestamptz),
 department_transport.approved_finance_month(date,int,text) from public,anon,authenticated,service_role;

create or replace function public.approved_department_packet(p_project text,p_dataset text,p_period date,p_revision integer,
 p_permission uuid,p_digest text,p_expires bigint,p_signature text)
returns jsonb language plpgsql stable strict security definer set search_path='' as $$
declare message text; k bytea; packet jsonb; epoch_now bigint:=floor(extract(epoch from statement_timestamp()))::bigint;
begin
 if p_dataset not in ('anime_title_viewing_monthly','anime_subscriptions_monthly') or p_signature !~ '^[0-9a-f]{128}$' or p_digest !~ '^[0-9a-f]{64}$'
   or p_revision<1 or p_expires<=epoch_now or p_expires>epoch_now+120 then return null; end if;
 select verify_key into k from department_transport.hq_verifier where project_ref=p_project;
 if not found then return null; end if;
 message:=concat_ws('|','loxada-transfer-v1',p_project,p_dataset,to_char(p_period,'YYYY-MM-DD'),p_revision,p_permission,p_digest,p_expires);
 if not pgsodium.crypto_sign_verify_detached(decode(p_signature,'hex'),convert_to(message,'UTF8'),k) then return null; end if;
 if p_dataset='anime_subscriptions_monthly' then
   return department_transport.approved_finance_month(p_period,p_revision,p_digest);
 end if;
 packet:=public.anime_approved_viewing_export(p_period,p_revision);
 if packet->>'dataset'=p_dataset and packet->>'revision'=p_revision::text
   and coalesce(packet->>'month',packet->>'day')=to_char(p_period,'YYYY-MM-DD')
   and encode(sha256(convert_to(packet::text,'UTF8')),'hex')=p_digest then return packet; end if;
 return null;
end $$;
revoke all on function public.approved_department_packet(text,text,date,integer,uuid,text,bigint,text) from public,anon,authenticated,service_role;
grant execute on function public.approved_department_packet(text,text,date,integer,uuid,text,bigint,text) to anon;
