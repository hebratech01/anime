
create table if not exists customer_catalog.demo_artwork (
 title_key text primary key references customer_catalog.demo_titles(title_key) on delete cascade,
 genre text not null, synopsis text not null, poster_path text not null check (poster_path like '/artwork/demo/%.svg'),
 origin text not null default 'original demo illustration' check (origin='original demo illustration')
);
alter table customer_catalog.demo_artwork enable row level security;
revoke all on customer_catalog.demo_artwork from public,anon,authenticated;
grant select on customer_catalog.demo_artwork to service_role;
insert into customer_catalog.demo_artwork(title_key,genre,synopsis,poster_path) values
('qa-cloudline-station','Science fiction','A station above the clouds becomes a crossroads for travelers searching for a vanished railway.','/artwork/demo/qa-cloudline-station.svg'),
('qa-copper-rain','Mystery','In a city of copper roofs and endless rain, a courier discovers a message hidden in the weather.','/artwork/demo/qa-copper-rain.svg'),
('qa-ember-observatory','Fantasy','A young astronomer studies the last sparks of a dying constellation.','/artwork/demo/qa-ember-observatory.svg'),
('qa-hollow-ridge','Adventure','An expedition crosses a mist-covered ridge where old maps no longer agree.','/artwork/demo/qa-hollow-ridge.svg'),
('qa-juniper-signal','Mystery','A radio operator follows a mysterious signal into a remote evergreen forest.','/artwork/demo/qa-juniper-signal.svg'),
('qa-lantern-harbor','Slice of life','At a quiet coastal harbor, a lantern keeper helps travelers find their way home.','/artwork/demo/qa-lantern-harbor.svg'),
('qa-lantern-harbor-after-dark','Mystery','Strange lights appear after midnight in a harbor that normally sleeps.','/artwork/demo/qa-lantern-harbor-after-dark.svg'),
('qa-night-garden','Fantasy','A hidden garden blooms under moonlight, revealing memories its visitors have forgotten.','/artwork/demo/qa-night-garden.svg'),
('qa-paper-moon-express','Fantasy','A night train carries a traveler through a dreamlike landscape beneath an enormous moon.','/artwork/demo/qa-paper-moon-express.svg'),
('qa-saltwind-atlas','Adventure','A young cartographer sets sail to map islands that shift with the tides.','/artwork/demo/qa-saltwind-atlas.svg'),
('qa-signal-orchard','Science fiction','An orchard of unusual antennas receives messages from a distant world.','/artwork/demo/qa-signal-orchard.svg')
on conflict(title_key) do nothing;

create or replace function public.anime_public_catalog_v2(p_query text,p_page integer,p_view text,p_year integer,p_season text,p_genre text,p_sort text)
returns jsonb language sql stable security invoker set search_path='' as $$
with args as (
 select (statement_timestamp() at time zone 'Asia/Tokyo')::date as today,statement_timestamp() as now_at,
 lower(btrim(coalesce(p_query,''))) as term,date_trunc('quarter',statement_timestamp() at time zone 'Asia/Tokyo')::date as season_start
 where p_page between 1 and 100000 and length(coalesce(p_query,''))<=100
 and p_view in ('all','new','upcoming') and p_sort in ('default','newest','oldest','az')
 and (p_year is null or p_year between 1900 and 2200)
 and (p_season is null or p_season in ('Winter','Spring','Summer','Fall'))
 and length(coalesce(p_genre,''))<=100
), visible as (
 select l.* from customer_catalog.listings l cross join args a
 where l.visible_from<=a.now_at and (l.visible_until is null or l.visible_until>a.now_at)
 and (l.withdrawn_at is null or l.withdrawn_at>a.now_at)
), live_group as (
 select l.title_key,min(l.title) title,count(distinct l.season_number)::int season_count,
 count(distinct (l.season_number,l.episode_number))::int episode_count,
 p.original_premiere_on premiere_on,(array_agg(l.id order by l.season_number,l.episode_number,l.id))[1] representative
 from visible l left join customer_catalog.title_premieres p on p.title_key=l.title_key
 group by l.title_key,p.original_premiere_on
), live as (
 select l.title_key,l.title,l.season_count,l.episode_count,l.premiere_on,false demo,'listed'::text availability,
 nullif(btrim(m.data->'title'->>'genre'),'') genre,
 case when m.data->'title'->'poster'->>'path' ~ '^/artwork/[a-zA-Z0-9/_-]+\.(webp|png|jpg|jpeg|svg)$' then m.data->'title'->'poster'->>'path' end poster_path
 from live_group l cross join lateral (select public.anime_listing_presentation(array[l.representative])->l.representative::text data) m
), previews as (
 select d.title_key,regexp_replace(d.title,'^\[QA\] *','') title,d.season_count,d.episode_count,d.scenario_release_on premiere_on,true demo,
 case when d.scenario_release_on>a.today then 'upcoming' else 'preview' end availability,m.genre,m.poster_path
 from customer_catalog.demo_titles d cross join args a left join customer_catalog.demo_artwork m on m.title_key=d.title_key
 where d.scenario_ends_on>a.today and not exists(select 1 from live l where l.title_key=d.title_key)
), classified as (
 select t.*,coalesce(t.premiere_on between a.season_start and a.today,false) and t.availability<>'upcoming' is_new,
 case extract(quarter from t.premiere_on) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' when 4 then 'Fall' end season,
 extract(year from t.premiere_on)::int season_year
 from (select * from live union all select * from previews) t cross join args a
), filtered as (
 select t.* from classified t cross join args a
 where (a.term='' or strpos(lower(t.title),a.term)>0)
 and (p_view='all' or (p_view='new' and is_new) or (p_view='upcoming' and availability='upcoming'))
 and (p_year is null or season_year=p_year)
 and (p_season is null or season=p_season)
 and (p_genre is null or genre=p_genre)
), ordered as (
 select *, row_number() over(order by
 case when p_sort='default' then case when is_new then 0 when availability='upcoming' then 2 else 1 end end,
 case when p_sort='default' and availability='upcoming' then premiere_on end asc nulls last,
 case when p_sort='newest' or (p_sort='default' and availability<>'upcoming') then premiere_on end desc nulls last,
 case when p_sort='oldest' then premiere_on end asc nulls last,title,title_key) rn
 from filtered
), result_page as (
 select * from ordered where rn between (p_page-1)*24+1 and p_page*24
)
select jsonb_build_object('season',case extract(quarter from a.today) when 1 then 'Winter' when 2 then 'Spring' when 3 then 'Summer' else 'Fall' end,
 'year',extract(year from a.today)::int,'total',(select count(*) from filtered),
 'years',coalesce((select jsonb_agg(y order by y desc) from (select distinct season_year y from classified where season_year is not null) t),'[]'::jsonb),
 'genres',coalesce((select jsonb_agg(g order by g) from (select distinct genre g from classified where genre is not null) t),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(to_jsonb(r)-'rn' order by rn) from result_page r),'[]'::jsonb))
from args a
$$;
revoke all on function public.anime_public_catalog_v2(text,integer,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.anime_public_catalog_v2(text,integer,text,integer,text,text,text) to service_role;

create or replace function public.anime_demo_artwork(p_title_key text)
returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('genre',a.genre,'synopsis',a.synopsis,'poster_path',a.poster_path)
from customer_catalog.demo_artwork a join customer_catalog.demo_titles d using(title_key)
where a.title_key=p_title_key and d.scenario_ends_on>(statement_timestamp() at time zone 'Asia/Tokyo')::date
$$;
revoke all on function public.anime_demo_artwork(text) from public,anon,authenticated;
grant execute on function public.anime_demo_artwork(text) to service_role;
