begin;
do $test$
declare u uuid:=gen_random_uuid(); l uuid:=gen_random_uuid(); paid uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); x uuid:=gen_random_uuid(); k text:='rollback-'||gen_random_uuid()::text; m date:=(date_trunc('month',now() at time zone 'Asia/Manila')-interval '1 month')::date; at_time timestamptz:=((m+interval '1 month'-interval '1 day'+interval '12 hours') at time zone 'Asia/Manila'); close_time timestamptz; events jsonb; result jsonb; row_data record; fp text; cutoff timestamptz:=statement_timestamp();
begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(u,k||'@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(u,'subscriber','Rollback fixture','active') on conflict(user_id) do update set account_type='subscriber',status='active';
 insert into customer_catalog.paid_periods(id,user_id,payment_evidence_ref,activation_ref,activated_at,ends_at) values(paid,u,k,k,at_time-interval '1 day',at_time-interval '1 day'+interval '720 hours');
 insert into customer_catalog.listings(id,source_key,title,title_key,season_number,episode_number,grant_ref,media_validation_ref,publication_ref,visible_from,visible_until) values(l,k,'Rollback title',k,1,1,k,k,k,at_time-interval '1 day',at_time+interval '1 day');
 insert into anime_playback.authorizations(id,subscriber,paid_period,listing_id,version_key,title_key,title,season,episode,country,duration_seconds,issued_at,expires_at,grant_ref,media_validation_ref,publication_ref,platform_clearance_ref,service_ready_ref,first_bytes_at)
 select z,u,paid,l,k,k,'Rollback title',1,1,'PH',120,at_time-interval '1 second',at_time+interval '1 hour',k,k,k,k,k,at_time from unnest(array[a,b,x]) z;
 perform public.anime_record_watch_start(a,k||'a',at_time);
 perform public.anime_record_watch_start(b,k||'b',at_time);
 perform public.anime_record_watch_start(x,k||'x',at_time);
 insert into anime_playback.excluded_attempt values(x,'test','rollback fixture');
 close_time:=at_time+interval '3 minutes';
 events:=jsonb_build_array(
  jsonb_build_object('ref','one','from',0,'to',10,'occurred_at',at_time+interval '10 seconds','ended',false,'rate_num',1,'rate_den',1),
  jsonb_build_object('ref','two','from',5,'to',20,'occurred_at',at_time+interval '25 seconds','ended',false,'rate_num',1,'rate_den',1),
  jsonb_build_object('ref','three','from',100,'to',120,'occurred_at',at_time+interval '150 seconds','ended',true,'rate_num',1,'rate_den',1));
 result:=public.anime_verified_coverage(m,(m+interval '1 month'-interval '1 day')::date,k,1);
 if result->>'eligible_starts'<>'2' or result->>'sealed_starts'<>'0' then raise exception 'Initial coverage incorrect';end if;
 select * into row_data from public.anime_viewing_report(m,(m+interval '1 month'-interval '1 day')::date,k,'episode','month');
 if row_data.starts<>2 or row_data.viewers<>1 or row_data.completions is not null or row_data.content_seconds is not null then raise exception 'Unsealed evidence shown as zero';end if;
 begin perform anime_playback.prepare_viewing_month(m,1,cutoff,2,'rollback coverage','rollback reconciliation',0,0);raise exception 'TEST FAIL incomplete close';exception when others then if sqlerrm<>'Independent attempt coverage incomplete' then raise;end if;end;
 begin perform public.anime_ingest_verified_attempt(a,'wrong',k||'a','test coverage',close_time,40,true,events);raise exception 'TEST FAIL wrong version';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 begin perform public.anime_ingest_verified_attempt(a,k,k||'a','test coverage',close_time,39,true,events);raise exception 'TEST FAIL wrong totals';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if exists(select 1 from anime_playback.progress where authorization_id=a) then raise exception 'Invalid packet was not atomic';end if;
 result:=public.anime_ingest_verified_attempt(a,k,k||'a','test coverage',close_time,40,true,events);fp:=result->>'digest';
 if result->>'seconds'<>'40' or result->>'ended'<>'true' or result->>'event_count'<>'3' then raise exception 'Verified union wrong';end if;
 result:=public.anime_ingest_verified_attempt(a,k,k||'a','test coverage',close_time,40,true,events);
 if result->>'digest' is distinct from fp or (select count(*) from anime_playback.progress where authorization_id=a)<>3 then raise exception 'Replay conflict or duplicate';end if;
 begin perform public.anime_ingest_verified_attempt(a,k,k||'a','changed coverage',close_time,40,true,events);raise exception 'TEST FAIL changed sealed receipt';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 select * into row_data from public.anime_viewing_report(m,(m+interval '1 month'-interval '1 day')::date,k,'episode','month');
 if row_data.completions is not null or row_data.content_seconds is not null then raise exception 'Partially covered aggregate shown as complete';end if;
 perform public.anime_ingest_verified_attempt(b,k,k||'b','independent zero interval coverage',close_time,0,false,'[]'::jsonb);
 select * into row_data from public.anime_viewing_report(m,(m+interval '1 month'-interval '1 day')::date,k,'episode','month');
 if row_data.starts<>2 or row_data.completions<>1 or row_data.content_seconds<>40 then raise exception 'Complete aggregate mismatch';end if;
 result:=anime_playback.prepare_viewing_month(m,1,cutoff,2,'rollback coverage','rollback reconciliation',1,40);
 if result->>'coverage'<>'withheld' or result->'rows'<>'[]'::jsonb then raise exception 'Small cohort not withheld';end if;
 if has_function_privilege('service_role','public.anime_record_watch_interval(uuid,integer,integer,integer,text,boolean,timestamptz,integer,integer)','execute') or has_function_privilege('authenticated','public.anime_ingest_verified_attempt(uuid,text,text,text,timestamptz,integer,boolean,jsonb)','execute') then raise exception 'Unsafe direct access';end if;
end $test$;
rollback;