-- Register pre-release concept art for the exact submitted school proposal.
begin;
do $seed$
declare item uuid; actor uuid;
begin
 select i.id into strict item from supply_work.items i join supply_work.revisions r
 on (r.item_id,r.revision)=(i.id,i.head)
 where r.state='submitted' and r.fields->>'external_id'='demo-paper-lagoon'
   and r.fields->>'namespace'='school-demo-original-animation';
 select u.id into strict actor from auth.users u join public.staff_roles a on a.user_id=u.id
 where u.email='admin1@mail.com' and a.role='dept_admin' and u.email_confirmed_at is not null
   and u.raw_app_meta_data->>'loxada_demo'='true';
 perform set_config('request.jwt.claim.sub',actor::text,true);
 insert into anime_playback.art_asset(item_id,asset_key,scope,season,episode,path,alt,origin) values
 (item,'paper-lagoon-concept','title',0,0,'/artwork/paper-lagoon-concept.webp','A folded-paper boat on a lagoon surrounded by paper reeds','demo-generated'),
 (item,'blank-episode','episode',1,1,'/artwork/blank-episode.webp','','placeholder')
 on conflict do nothing;
 if not exists(select from anime_playback.presentation p where (p.item_id,p.season,p.episode)=(item,0,0)) then
   if not public.anime_save_artwork(item,0,0,0,null,null,null,
       'paper-lagoon-concept',null,null,'paper-lagoon-concept') then raise exception 'Could not save Paper Lagoon artwork'; end if;
 end if;
 if not exists(select from anime_playback.presentation p where (p.item_id,p.season,p.episode)=(item,1,1)) then
   if not public.anime_save_artwork(item,1,1,0,null,null,null,'blank-episode',null,null,null) then raise exception 'Could not save Paper Lagoon episode artwork'; end if;
 end if;
end $seed$;
commit;
