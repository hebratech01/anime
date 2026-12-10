
create or replace function public.anime_public_title_detail(p_title_key text)
returns jsonb language sql stable security invoker set search_path = '' as $$
with args as (
 select statement_timestamp() as now_at, (statement_timestamp() at time zone 'Asia/Tokyo')::date as today
 where length(p_title_key) between 1 and 200
), visible as (
 select l.id,l.title,l.season_number,l.episode_number
 from customer_catalog.listings l cross join args a
 where l.title_key=p_title_key and l.visible_from<=a.now_at
 and (l.visible_until is null or l.visible_until>a.now_at)
 and (l.withdrawn_at is null or l.withdrawn_at>a.now_at)
), live as (
 select min(title) as title,count(distinct season_number)::int as season_count,
 count(distinct (season_number,episode_number))::int as episode_count,
 jsonb_agg(jsonb_build_object('id',id,'season',season_number,'episode',episode_number) order by season_number,episode_number,id) as episodes
 from visible having count(*)>0
), picked as (
 select l.title,l.season_count,l.episode_count,p.original_premiere_on as premiere_on,false as demo,'listed'::text as availability,l.episodes
 from live l left join customer_catalog.title_premieres p on p.title_key=p_title_key
 union all
 select regexp_replace(d.title,'^\[QA\] *',''),d.season_count,d.episode_count,d.scenario_release_on,true,
 case when d.scenario_release_on>a.today then 'upcoming' else 'preview' end,'[]'::jsonb
 from customer_catalog.demo_titles d cross join args a
 where d.title_key=p_title_key and d.scenario_ends_on>a.today and not exists(select 1 from live)
)
select to_jsonb(p)||jsonb_build_object('title_key',p_title_key,'season',case extract(quarter from p.premiere_on) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' when 4 then 'Fall' end,'season_year',extract(year from p.premiere_on)::int)
from picked p
$$;
revoke all on function public.anime_public_title_detail(text) from public,anon,authenticated;
grant execute on function public.anime_public_title_detail(text) to service_role;
