create table customer_catalog.demo_titles (
  title_key text primary key check (title_key ~ '^qa-[a-z0-9-]{1,100}$'),
  title text not null unique check (title like '[QA] %' and length(btrim(title)) between 6 and 180),
  season_count integer not null check (season_count > 0),
  episode_count integer not null check (episode_count >= season_count),
  scenario_release_on date not null,
  scenario_ends_on date not null check (scenario_ends_on > scenario_release_on)
);

comment on table customer_catalog.demo_titles is
  'Publicly labeled classroom catalog previews. Scenario dates do not represent commercial releases or confer viewing access.';

alter table customer_catalog.demo_titles enable row level security;
revoke all on customer_catalog.demo_titles from public, anon, authenticated, service_role;
grant select on customer_catalog.demo_titles to service_role;

create or replace function public.department_public_offers(p_query text, p_page integer)
returns jsonb language sql stable security invoker set search_path = '' as $$
  with args as (
    select lower(btrim(coalesce(p_query,''))) as term,
      statement_timestamp() as now_at,
      (statement_timestamp() at time zone 'Asia/Manila')::date as today
    where p_page between 1 and 100000 and length(coalesce(p_query,'')) <= 100
  ), demo_status as (
    select d.*, case
      when d.scenario_release_on > a.today then 'Upcoming'
      when d.scenario_ends_on <= a.today then 'Window ended'
      when d.scenario_release_on <= (a.today - interval '1 year')::date then 'Older title'
      when d.scenario_release_on >= a.today - 14 then 'Recently released'
      else 'Currently available'
    end as status
    from customer_catalog.demo_titles d cross join args a
  ), offers as (
    select l.title, 'Season ' || l.season_number || ' · Episode ' || l.episode_number as label,
      0 as display_group, l.id::text as tie_breaker
    from customer_catalog.listings l cross join args a
    where l.visible_from <= a.now_at
      and (l.visible_until is null or l.visible_until > a.now_at)
      and (l.withdrawn_at is null or l.withdrawn_at > a.now_at)
      and (a.term = '' or strpos(lower(l.title),a.term) > 0)
    union all
    select d.title,
      d.status || ' · QA preview · ' || d.season_count || case when d.season_count = 1 then ' season · ' else ' seasons · ' end
      || d.episode_count || case when d.episode_count = 1 then ' episode · ' else ' episodes · ' end
      || to_char(d.scenario_release_on,'Mon FMDD, YYYY') || ' to ' || to_char(d.scenario_ends_on - 1,'Mon FMDD, YYYY'),
      case d.status when 'Currently available' then 1 when 'Recently released' then 2
        when 'Older title' then 3 when 'Upcoming' then 4 else 5 end,
      d.title_key
    from demo_status d cross join args a
    where a.term = '' or strpos(lower(d.title),a.term) > 0 or strpos(lower(d.status),a.term) > 0
  )
  select coalesce(jsonb_agg(jsonb_build_object('title',title, 'label',label)
      order by display_group,title,tie_breaker),'[]'::jsonb)
  from (
    select title,label,display_group,tie_breaker from offers
    order by display_group,title,tie_breaker
    limit 25 offset ((least(greatest(p_page,1),100000)-1)*24)
  ) page
$$;

revoke all on function public.department_public_offers(text,integer) from public, anon, authenticated;
grant execute on function public.department_public_offers(text,integer) to service_role;
