
-- A public announcement must derive from an approved release decision, not QA fixtures.
grant select (listing,clearance) on anime_playback.release_decisions to service_role;
grant select (id,revoked_at,rights_start,rights_end) on anime_playback.release_clearances to service_role;
create or replace view customer_catalog.approved_public_episodes with (security_invoker=true) as
select l.id,l.title_key,l.title,l.season_number,l.episode_number,l.visible_from,l.visible_until,
       l.visible_from>statement_timestamp() as scheduled
from customer_catalog.listings l
join anime_playback.release_decisions d on d.listing=l.id
join anime_playback.release_clearances c on c.id=d.clearance
where l.withdrawn_at is null and c.revoked_at is null
  and c.rights_end>greatest(l.visible_from,statement_timestamp())
  and c.rights_start<=greatest(l.visible_from,statement_timestamp())
  and (l.visible_until is null or l.visible_until>greatest(l.visible_from,statement_timestamp()))
  and l.visible_from<=statement_timestamp()+interval '90 days';
revoke all on customer_catalog.approved_public_episodes from public,anon,authenticated;
grant select on customer_catalog.approved_public_episodes to service_role;

create or replace function public.anime_public_catalog_v2(p_query text,p_page integer,p_view text,p_year integer,p_season text,p_genre text,p_sort text)
returns jsonb language sql stable security invoker set search_path='' as $$
with args as (
 select (statement_timestamp() at time zone 'Asia/Tokyo')::date as today,
 date_trunc('quarter',statement_timestamp() at time zone 'Asia/Tokyo')::date as season_start,
 lower(btrim(coalesce(p_query,''))) term
 where p_page between 1 and 100000 and length(coalesce(p_query,''))<=100
 and p_view in ('all','new','upcoming') and p_sort in ('default','newest','oldest','az')
 and (p_year is null or p_year between 1900 and 2200)
 and (p_season is null or p_season in ('Winter','Spring','Summer','Fall'))
 and length(coalesce(p_genre,''))<=100
), grouped as (
 select e.title_key,min(e.title) title,count(distinct e.season_number) filter(where not e.scheduled)::int season_count,
 count(distinct (e.season_number,e.episode_number)) filter(where not e.scheduled)::int episode_count,
 p.original_premiere_on premiere_on,bool_and(e.scheduled) upcoming,
 min(e.visible_from) filter(where e.scheduled) release_at,
 (array_agg(e.id order by e.scheduled,e.season_number,e.episode_number,e.id) filter(where not e.scheduled))[1] representative
 from customer_catalog.approved_public_episodes e cross join args a
 left join customer_catalog.title_premieres p on p.title_key=e.title_key
 group by e.title_key,p.original_premiere_on
), classified as (
 select g.title_key,g.title,g.season_count,g.episode_count,g.premiere_on,g.release_at,
 false demo,case when g.upcoming then 'upcoming' else 'listed' end availability,
 coalesce(g.premiere_on between a.season_start and a.today,false) and not g.upcoming is_new,
 case extract(quarter from g.premiere_on) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' when 4 then 'Fall' end season,
 extract(year from g.premiere_on)::int season_year,
 nullif(btrim(m.data->'title'->>'genre'),'') genre,
 case when m.data->'title'->'poster'->>'path' ~ '^/artwork/[a-zA-Z0-9/_-]+[.](webp|png|jpg|jpeg|svg)$' then m.data->'title'->'poster'->>'path' end poster_path
 from grouped g cross join args a
 left join lateral (select public.anime_listing_presentation(array[g.representative])->g.representative::text data where g.representative is not null) m on true
), filtered as (
 select t.* from classified t cross join args a
 where (a.term='' or strpos(lower(t.title),a.term)>0)
 and (p_view='all' or (p_view='new' and is_new) or (p_view='upcoming' and availability='upcoming'))
 and (p_year is null or season_year=p_year) and (p_season is null or season=p_season)
 and (p_genre is null or genre=p_genre)
), ordered as (
 select *,row_number() over(order by
 case when p_sort='default' then case when is_new then 0 when availability='upcoming' then 2 else 1 end end,
 case when p_sort='default' and availability='upcoming' then release_at end asc nulls last,
 case when p_sort='newest' or (p_sort='default' and availability<>'upcoming') then premiere_on end desc nulls last,
 case when p_sort='oldest' then premiere_on end asc nulls last,title,title_key) rn from filtered
), result_page as (select * from ordered where rn between (p_page-1)*24+1 and p_page*24)
select jsonb_build_object('season',case extract(quarter from a.today) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' else 'Fall' end,
 'year',extract(year from a.today)::int,'total',(select count(*) from filtered),
 'years',coalesce((select jsonb_agg(y order by y desc) from (select distinct season_year y from classified where season_year is not null)t),'[]'::jsonb),
 'genres',coalesce((select jsonb_agg(g order by g) from (select distinct genre g from classified where genre is not null)t),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(to_jsonb(r)-'rn' order by rn) from result_page r),'[]'::jsonb))
from args a
$$;

create or replace function public.anime_public_title_detail(p_title_key text)
returns jsonb language sql stable security invoker set search_path='' as $$
with grouped as (
 select min(e.title) title,count(distinct e.season_number) filter(where not e.scheduled)::int season_count,
 count(distinct (e.season_number,e.episode_number)) filter(where not e.scheduled)::int episode_count,
 bool_and(e.scheduled) upcoming,min(e.visible_from) filter(where e.scheduled) release_at,
 coalesce(jsonb_agg(jsonb_build_object('id',e.id,'season',e.season_number,'episode',e.episode_number) order by e.season_number,e.episode_number,e.id) filter(where not e.scheduled),'[]'::jsonb) episodes
 from customer_catalog.approved_public_episodes e where e.title_key=p_title_key and length(p_title_key) between 1 and 200
 having count(*)>0
)
select jsonb_build_object('title_key',p_title_key,'title',g.title,'season_count',g.season_count,'episode_count',g.episode_count,
 'demo',false,'availability',case when g.upcoming then 'upcoming' else 'listed' end,'release_at',g.release_at,
 'premiere_on',p.original_premiere_on,'season',case extract(quarter from p.original_premiere_on) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' when 4 then 'Fall' end,
 'season_year',extract(year from p.original_premiere_on)::int,'episodes',g.episodes)
from grouped g left join customer_catalog.title_premieres p on p.title_key=p_title_key
$$;

create or replace function public.anime_public_seasonal_catalog(p_query text,p_page integer,p_view text)
returns jsonb language sql stable security invoker set search_path='' as $$
select public.anime_public_catalog_v2(p_query,p_page,p_view,null,null,null,'default')
$$;

create or replace function public.department_public_offers(p_query text,p_page integer)
returns jsonb language sql stable security invoker set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('title',title,'label',case when scheduled then 'Coming soon' else 'Season '||season_number||' · Episode '||episode_number end) order by scheduled,title,id),'[]'::jsonb)
from (select * from customer_catalog.approved_public_episodes
 where p_page between 1 and 100000 and length(coalesce(p_query,''))<=100
 and (coalesce(btrim(p_query),'')='' or strpos(lower(title),lower(btrim(p_query)))>0)
 order by scheduled,title,id limit 25 offset ((least(greatest(p_page,1),100000)-1)*24)) p
$$;
revoke all on function public.anime_public_catalog_v2(text,integer,text,integer,text,text,text),public.anime_public_title_detail(text),public.anime_public_seasonal_catalog(text,integer,text),public.department_public_offers(text,integer) from public,anon,authenticated;
grant execute on function public.anime_public_catalog_v2(text,integer,text,integer,text,text,text),public.anime_public_title_detail(text),public.anime_public_seasonal_catalog(text,integer,text),public.department_public_offers(text,integer) to service_role;
