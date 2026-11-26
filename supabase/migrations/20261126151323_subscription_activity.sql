-- One row per selected Manila calendar period for the single prepaid offer.
create function public.anime_subscription_activity(p_year integer, p_level text)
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
    select user_id,min(activated_at) as started from customer_catalog.paid_periods group by user_id
  )
  select label,
    (select count(*) from first_starts where started >= lo and started < hi and started <= statement_timestamp()),
    (select count(distinct user_id) from customer_catalog.paid_periods where terminated_at >= lo and terminated_at < hi
      and terminated_at < ends_at and terminated_at <= statement_timestamp()),
    case when hi <= statement_timestamp() then (select count(distinct user_id) from customer_catalog.paid_periods
      where activated_at < hi and least(ends_at,coalesce(terminated_at,ends_at)) >= hi
        and least(ends_at,coalesce(terminated_at,ends_at)) > activated_at) end
  from periods
  where exists (select 1 from customer_catalog.paid_periods where activated_at <= statement_timestamp())
  order by label
$$;
revoke all on function public.anime_subscription_activity(integer,text) from public, anon, authenticated;
grant execute on function public.anime_subscription_activity(integer,text) to service_role;
