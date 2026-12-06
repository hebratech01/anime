-- Editorial presentation is separate from media, clearance, entitlements and viewing.
create table anime_playback.art_asset (
 item_id uuid not null references supply_work.items(id),
 asset_key text not null check (asset_key ~ '^[a-z0-9-]{1,100}$'),
 scope text not null check (scope in ('title','episode','still')),
 season integer not null, episode integer not null,
 path text not null check (path ~ '^/artwork/[a-z0-9-]+[.]webp$'),
 alt text not null check (length(alt) <= 240),
 origin text not null check (origin in ('uploaded','demo-generated','placeholder')),
 primary key (item_id,asset_key),
 check ((scope='title' and season=0 and episode=0) or
        (scope in ('episode','still') and season between 1 and 9999 and episode between 1 and 9999))
);
create table anime_playback.presentation (
 item_id uuid not null references supply_work.items(id),
 season integer not null, episode integer not null,
 synopsis text check (length(synopsis) between 1 and 800),
 genre text check (length(genre) between 1 and 60),
 episode_title text check (length(episode_title) between 1 and 180),
 thumbnail text, poster text, hero text, preview text,
 updated_by uuid not null references auth.users(id),
 revision integer not null default 1,
 primary key (item_id,season,episode),
 foreign key (item_id,thumbnail) references anime_playback.art_asset,
 foreign key (item_id,poster) references anime_playback.art_asset,
 foreign key (item_id,hero) references anime_playback.art_asset,
 foreign key (item_id,preview) references anime_playback.art_asset,
 check ((season=0 and episode=0 and episode_title is null)
     or (season between 1 and 9999 and episode between 1 and 9999 and genre is null and poster is null and hero is null))
);
alter table anime_playback.art_asset enable row level security;
alter table anime_playback.presentation enable row level security;
revoke all on anime_playback.art_asset,anime_playback.presentation from public,anon,authenticated,service_role;

create function anime_playback.presentation_info(p_item uuid,p_season integer,p_episode integer)
returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(p)-'item_id'-'updated_by'
  || jsonb_build_object('thumbnail',to_jsonb(t)-'item_id','poster',to_jsonb(o)-'item_id',
      'hero',to_jsonb(h)-'item_id','preview',to_jsonb(v)-'item_id',
      'stills',case when p.season>0 then coalesce((select jsonb_agg(to_jsonb(a)-'item_id' order by a.asset_key)
        from anime_playback.art_asset a where a.item_id=p.item_id and a.scope='still' and (a.season,a.episode)=(p.season,p.episode)), '[]'::jsonb) else '[]'::jsonb end)
 from anime_playback.presentation p
 left join anime_playback.art_asset t on (t.item_id,t.asset_key)=(p.item_id,p.thumbnail)
 left join anime_playback.art_asset o on (o.item_id,o.asset_key)=(p.item_id,p.poster)
 left join anime_playback.art_asset h on (h.item_id,h.asset_key)=(p.item_id,p.hero)
 left join anime_playback.art_asset v on (v.item_id,v.asset_key)=(p.item_id,p.preview)
 where (p.item_id,p.season,p.episode)=(p_item,p_season,p_episode)
$$;
revoke all on function anime_playback.presentation_info(uuid,integer,integer) from public,anon,authenticated,service_role;

create function public.anime_artwork_admin(p_item uuid,p_season integer,p_episode integer)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform commercial_work.admin();
 return jsonb_build_object(
 'titles',coalesce((select jsonb_agg(to_jsonb(x) order by x.title,x.id)
   from (select i.id,r.title from supply_work.items i join supply_work.revisions r
     on (r.item_id,r.revision)=(i.id,i.head) where r.state='submitted'
     order by r.title,i.id limit 200) x),'[]'::jsonb),
 'assets',coalesce((select jsonb_agg(to_jsonb(a)-'item_id' order by a.asset_key)
   from anime_playback.art_asset a where a.item_id=p_item),'[]'::jsonb),
 'title',anime_playback.presentation_info(p_item,0,0),
 'episode',anime_playback.presentation_info(p_item,p_season,p_episode));
end $$;

create function public.anime_save_artwork(p_item uuid,p_season integer,p_episode integer,p_expected integer,
 p_synopsis text,p_genre text,p_episode_title text,p_thumbnail text,p_poster text,p_hero text,p_preview text)
returns boolean language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); expected_scope text;
begin
 if p_expected is null or p_expected<0 or p_season is null or p_episode is null
    or not ((p_season=0 and p_episode=0) or (p_season between 1 and 9999 and p_episode between 1 and 9999))
    or not exists(select 1 from supply_work.items i join supply_work.revisions r on (r.item_id,r.revision)=(i.id,i.head)
        where i.id=p_item and r.state='submitted') then return false; end if;
 expected_scope:=case when p_season=0 then 'title' else 'episode' end;
 if exists(select 1 from unnest(array[p_thumbnail,p_poster,p_hero,p_preview]) key
   where key is not null and not exists(select 1 from anime_playback.art_asset a
     where a.item_id=p_item and a.asset_key=key and a.scope=expected_scope and (a.season,a.episode)=(p_season,p_episode))) then return false; end if;
 if p_expected=0 then
   insert into anime_playback.presentation(item_id,season,episode,synopsis,genre,episode_title,thumbnail,poster,hero,preview,updated_by)
   values(p_item,p_season,p_episode,p_synopsis,p_genre,p_episode_title,p_thumbnail,p_poster,p_hero,p_preview,actor)
   on conflict do nothing;
 else
   update anime_playback.presentation p set synopsis=p_synopsis,genre=p_genre,episode_title=p_episode_title,
      thumbnail=p_thumbnail,poster=p_poster,hero=p_hero,preview=p_preview,updated_by=actor,revision=p.revision+1
   where (p.item_id,p.season,p.episode,p.revision)=(p_item,p_season,p_episode,p_expected);
 end if;
 return found;
end $$;
revoke all on function public.anime_artwork_admin(uuid,integer,integer),
 public.anime_save_artwork(uuid,integer,integer,integer,text,text,text,text,text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.anime_artwork_admin(uuid,integer,integer),
 public.anime_save_artwork(uuid,integer,integer,integer,text,text,text,text,text,text,text) to authenticated;

-- Customer artwork is visible only for currently published listings. No private object IDs or rights evidence.
create function public.anime_listing_presentation(p_listings uuid[])
returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_object_agg(l.id,jsonb_build_object(
    'title',anime_playback.presentation_info(c.item_id,0,0),
    'episode',anime_playback.presentation_info(c.item_id,c.season,c.episode),
    'duration_seconds',c.duration_seconds)), '{}'::jsonb)
 from customer_catalog.listings l join anime_playback.release_decisions d on d.listing=l.id
 join anime_playback.release_clearances c on c.id=d.clearance
 where cardinality(p_listings) between 1 and 25 and l.id=any(p_listings)
 and l.visible_from<=statement_timestamp() and (l.visible_until is null or l.visible_until>statement_timestamp())
 and l.withdrawn_at is null and c.revoked_at is null
$$;
revoke all on function public.anime_listing_presentation(uuid[]) from public,anon,authenticated,service_role;
grant execute on function public.anime_listing_presentation(uuid[]) to service_role;

-- Preserve the existing school-sample audience and source revision checks.
create or replace function public.school_customer_samples(p_query text default '') returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not exists(select 1 from auth.users u join public.portal_accounts a on a.user_id=u.id
 where u.id=auth.uid() and u.email_confirmed_at is not null and u.raw_app_meta_data->>'loxada_demo'='true'
 and a.account_type='subscriber' and a.status='active') then raise insufficient_privilege; end if;
 if p_query is null or length(p_query)>100 then raise exception 'Invalid search';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'slug',s.slug,'title',s.title,'summary',s.summary,'kind',s.kind,'content',s.content,
  'presentation',anime_playback.presentation_info(s.source_item,0,0)) order by s.title),'[]'::jsonb)
 from (select s.* from customer_catalog.school_samples s join supply_work.items i on i.id=s.source_item
 join supply_work.revisions r on r.item_id=i.id and r.revision=s.source_revision
 join auth.users owner on owner.id=i.owner_id
 where s.withdrawn_at is null and i.head=s.source_revision and r.state='submitted'
 and i.supplier_role='licensor' and owner.raw_app_meta_data->>'loxada_demo'='true'
 and (btrim(p_query)='' or strpos(lower(s.title),lower(btrim(p_query)))>0)
 order by s.title limit 24) s);
end $$;
revoke all on function public.school_customer_samples(text) from public,anon,authenticated,service_role;
grant execute on function public.school_customer_samples(text) to authenticated;

-- Reuse the existing owner/staff media gate for delivery workspaces.
create function public.anime_delivery_presentation(p_delivery uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if public.anime_delivery_media_status(p_delivery) is null then return null; end if;
 return (select anime_playback.presentation_info(r.item_id,0,0) from commercial_work.delivery d
   join commercial_work.request r on r.id=d.request_id where d.id=p_delivery);
end $$;
revoke all on function public.anime_delivery_presentation(uuid) from public,anon,authenticated,service_role;
grant execute on function public.anime_delivery_presentation(uuid) to authenticated;
