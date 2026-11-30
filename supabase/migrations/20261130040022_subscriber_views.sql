create function anime_playback.is_subscriber(p_actor uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select exists(select from public.portal_accounts where user_id=p_actor and account_type='subscriber' and status='active')
 and not exists(select from public.staff_roles where user_id=p_actor)
$$;
revoke all on function anime_playback.is_subscriber(uuid) from public,anon,authenticated;

create function public.anime_my_plan(p_actor uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 with periods as (
   select id,activated_at,ends_at,terminated_at,row_number() over(order by activated_at,id) as number
   from customer_catalog.paid_periods where user_id=p_actor and activated_at<=statement_timestamp()
 ), active as (select * from periods where least(ends_at,terminated_at)>statement_timestamp()),
 history as (select * from periods order by activated_at desc,id desc limit 13 offset ((greatest(1,least(100000,p_page))-1)*12))
 select jsonb_build_object('state',(select case count(*) when 0 then 'inactive' when 1 then 'active' else 'unavailable' end from active),
 'from',(select min(activated_at) from active having count(*)=1),'until',(select min(least(ends_at,terminated_at)) from active having count(*)=1),
 'periods',coalesce((select jsonb_agg(jsonb_build_object('number',number,'from',activated_at,'until',least(ends_at,terminated_at),
 'endedEarly',coalesce(terminated_at<ends_at,false)) order by activated_at desc,id desc) from history),'[]'::jsonb))
 where anime_playback.is_subscriber(p_actor) and p_page between 1 and 100000
$$;

create function anime_playback.resume_points(p_actor uuid)
returns table(listing_id uuid,position_seconds integer,last_progress timestamptz)
language sql stable security invoker set search_path='' as $$
 with latest as (
  select distinct on(g.listing_id) g.id,g.listing_id
  from anime_playback.authorizations g join anime_playback.attempts a on a.authorization_id=g.id
  join anime_playback.media m on m.listing_id=g.listing_id and m.version_key=g.version_key
  where g.subscriber=p_actor and a.started_at>statement_timestamp()-interval '90 days'
  order by g.listing_id,a.started_at desc,g.id
 ), intervals as (
  select l.listing_id,range_agg(p.coverage) as covered,max(p.observed_at) as last_progress
  from latest l join anime_playback.progress p on p.authorization_id=l.id
  group by l.listing_id having not bool_or(p.confirmed_end)
 ) select i.listing_id,upper(r),i.last_progress from intervals i cross join lateral unnest(i.covered) r where lower(r)=0
$$;
revoke all on function anime_playback.resume_points(uuid) from public,anon,authenticated;

create function public.anime_continue_watching(p_actor uuid,p_country text)
returns table(id uuid,title text,season integer,episode integer,position_seconds integer)
language sql stable security definer set search_path='' as $$
 select l.id,l.title,l.season_number,l.episode_number,r.position_seconds from anime_playback.resume_points(p_actor) r
 join customer_catalog.listings l on l.id=r.listing_id join anime_playback.media m on m.listing_id=l.id
 where anime_playback.is_subscriber(p_actor) and p_country=any(m.countries) and l.visible_from<=statement_timestamp()
 and (l.visible_until is null or l.visible_until>statement_timestamp()) and (l.withdrawn_at is null or l.withdrawn_at>statement_timestamp())
 and (select count(*) from customer_catalog.paid_periods e where e.user_id=p_actor and e.activated_at<=statement_timestamp() and least(e.ends_at,e.terminated_at)>statement_timestamp())=1
 order by r.last_progress desc,l.id limit 12
$$;

create function public.anime_episode_info(p_actor uuid,p_listing uuid,p_country text)
returns jsonb language sql stable security definer set search_path='' as $$
 with visible as (
   select l.* from customer_catalog.listings l where l.visible_from<=statement_timestamp()
   and (l.visible_until is null or l.visible_until>statement_timestamp()) and (l.withdrawn_at is null or l.withdrawn_at>statement_timestamp())
 ), episode as (select * from visible where id=p_listing), paid as (
   select count(*) as n from customer_catalog.paid_periods e where e.user_id=p_actor and e.activated_at<=statement_timestamp()
   and least(e.ends_at,e.terminated_at)>statement_timestamp()
 )
 select jsonb_build_object('title',l.title,'season',l.season_number,'episode',l.episode_number,
 'state',case when m.listing_id is null or p_country is null then 'unavailable' when not p_country=any(m.countries) then 'region'
 when paid.n=0 then 'plan' when paid.n=1 then 'eligible' else 'unavailable' end,
 'resume',(select position_seconds from anime_playback.resume_points(p_actor) where listing_id=p_listing),
 'next',(select n.id from visible n join anime_playback.media nm on nm.listing_id=n.id
 where n.title_key=l.title_key and (n.season_number,n.episode_number)>(l.season_number,l.episode_number) and p_country=any(nm.countries) and paid.n=1
 order by n.season_number,n.episode_number,n.id limit 1))
 from episode l cross join paid left join anime_playback.media m on m.listing_id=l.id where anime_playback.is_subscriber(p_actor)
$$;
revoke all on function public.anime_my_plan(uuid,integer), public.anime_continue_watching(uuid,text),public.anime_episode_info(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.anime_my_plan(uuid,integer), public.anime_continue_watching(uuid,text),public.anime_episode_info(uuid,uuid,text) to service_role;
