
create table if not exists customer_catalog.title_premieres (
 title_key text primary key,
 original_premiere_on date not null,
 source_ref text not null check (length(btrim(source_ref)) > 0)
);
alter table customer_catalog.title_premieres enable row level security;
revoke all on customer_catalog.title_premieres from public, anon, authenticated;
grant select, insert, update on customer_catalog.title_premieres to service_role;

create or replace function public.anime_public_seasonal_catalog(p_query text, p_page integer, p_view text)
returns jsonb language sql stable security invoker set search_path = '' as $$
with args as (
 select (statement_timestamp() at time zone 'Asia/Tokyo')::date as today,
 statement_timestamp() as now_at, lower(btrim(coalesce(p_query,''))) as term,
 date_trunc('quarter', statement_timestamp() at time zone 'Asia/Tokyo')::date as season_start
 where p_page between 1 and 100000 and length(coalesce(p_query,'')) <= 100
 and p_view in ('all','new','upcoming')
), live as (
 select l.title_key, min(l.title) as title, count(distinct l.season_number)::int as season_count,
 count(distinct (l.season_number,l.episode_number))::int as episode_count,
 p.original_premiere_on as premiere_on, false as demo, 'listed'::text as availability
 from customer_catalog.listings l cross join args a
 left join customer_catalog.title_premieres p on p.title_key=l.title_key
 where l.visible_from<=a.now_at and (l.visible_until is null or l.visible_until>a.now_at)
 and (l.withdrawn_at is null or l.withdrawn_at>a.now_at)
 group by l.title_key,p.original_premiere_on
), previews as (
 select d.title_key, regexp_replace(d.title,'^\[QA\] *','') as title, d.season_count,d.episode_count,
 d.scenario_release_on as premiere_on,true as demo,
 case when d.scenario_release_on>a.today then 'upcoming' else 'preview' end as availability
 from customer_catalog.demo_titles d cross join args a
 where d.scenario_ends_on>a.today and not exists(select 1 from live l where l.title_key=d.title_key)
), classified as (
 select t.*, coalesce(t.premiere_on between a.season_start and a.today,false) and t.availability<>'upcoming' as is_new,
 case extract(quarter from t.premiere_on) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' when 4 then 'Fall' end as season,
 extract(year from t.premiere_on)::int as season_year
 from (select * from live union all select * from previews) t cross join args a
 where a.term='' or strpos(lower(t.title),a.term)>0
), filtered as (
 select * from classified where p_view='all' or (p_view='new' and is_new) or (p_view='upcoming' and availability='upcoming')
), ordered as (
 select *, case when is_new then 0 when availability='upcoming' then 2 else 1 end as sort_group
 from filtered
 order by sort_group, case when availability='upcoming' then premiere_on end asc,
 case when availability<>'upcoming' then premiere_on end desc nulls last,title,title_key
 limit 25 offset ((least(greatest(p_page,1),100000)-1)*24)
)
select jsonb_build_object('season',case extract(quarter from a.today) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' else 'Fall' end,
 'year',extract(year from a.today)::int,
 'items',coalesce((select jsonb_agg(to_jsonb(o)-'sort_group' order by sort_group, case when availability='upcoming' then premiere_on end asc,case when availability<>'upcoming' then premiere_on end desc nulls last,title,title_key) from ordered o),'[]'::jsonb))
from args a
$$;
revoke all on function public.anime_public_seasonal_catalog(text,integer,text) from public,anon,authenticated;
grant execute on function public.anime_public_seasonal_catalog(text,integer,text) to service_role;
