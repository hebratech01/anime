-- Register the deployed classroom assets against the verified current sample.
begin;
do $seed$
declare item uuid; actor uuid;
begin
 select s.source_item into strict item from customer_catalog.school_samples s
 join supply_work.items i on i.id=s.source_item and i.head=s.source_revision
 join supply_work.revisions r on (r.item_id,r.revision)=(i.id,i.head)
 where s.slug='glass-ferry' and s.withdrawn_at is null and r.state='submitted';
 select u.id into strict actor from auth.users u join public.staff_roles a on a.user_id=u.id
 where u.email='admin1@mail.com' and a.role='dept_admin' and u.email_confirmed_at is not null
   and u.raw_app_meta_data->>'loxada_demo'='true';
 perform set_config('request.jwt.claim.sub',actor::text,true);
 insert into anime_playback.art_asset(item_id,asset_key,scope,season,episode,path,alt,origin) values
 (item,'harbor-landscape','title',0,0,'/artwork/glass-ferry-harbor.webp','A white ferry crossing a blue harbor at sunset','demo-generated'),
 (item,'harbor-poster','title',0,0,'/artwork/glass-ferry-poster.webp','A sunset over the harbor and the Glass Ferry','demo-generated'),
 (item,'blank-episode','episode',1,1,'/artwork/blank-episode.webp','','placeholder')
 on conflict do nothing;
 if not exists(select from anime_playback.presentation p where (p.item_id,p.season,p.episode)=(item,0,0)) then
   if not public.anime_save_artwork(item,0,0,0,'A quiet ferry crossing through an island harbor of reflected sunset light.','Coastal drama',null,
       'harbor-landscape','harbor-poster','harbor-landscape','harbor-landscape') then raise exception 'Could not save Glass Ferry title artwork'; end if;
 end if;
 if not exists(select from anime_playback.presentation p where (p.item_id,p.season,p.episode)=(item,1,1)) then
   if not public.anime_save_artwork(item,1,1,0,null,null,'The Crossing','blank-episode',null,null,null) then raise exception 'Could not save Glass Ferry episode artwork'; end if;
 end if;
end $seed$;
commit;
