-- Synthetic scenario, rollback by default; never run as a production seed.
begin;
do $test$
declare supplier uuid:=gen_random_uuid(); relation_id uuid; application_id uuid:=gen_random_uuid(); qualification_id uuid:=gen_random_uuid(); offer_id uuid:=gen_random_uuid(); application_stamp timestamptz; u uuid:=gen_random_uuid(); maker uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); first_p uuid; future_p uuid; current_period uuid; future_period uuid; unused_id uuid; dup_id uuid; future_charge uuid; k text:='demo-anime-'||gen_random_uuid()::text; result jsonb; stamp timestamptz;
begin
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict u from auth.users where email='demo-anime-customer@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(u,k||'customer@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict maker from auth.users where email='demo-anime-admin@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(maker,k||'admin@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict reviewer from auth.users where email='demo-anime-finance@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(reviewer,k||'finance@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict supplier from auth.users where email='demo-anime-supplier@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(supplier,k||'supplier@example.invalid',now(),'{}','{}');
 end if;
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(u,'subscriber','[DEMO] Harbor participant','active') on conflict(user_id) do update set account_type='subscriber',status='active';
 insert into public.staff_roles(user_id,role) values(maker,'dept_admin'),(reviewer,'dept_admin');
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until) values(maker,'payment','test',now()-interval '1 day',now()+interval '1 day'),(maker,'finance','test',now()-interval '1 day',now()+interval '1 day'),(reviewer,'finance','test',now()-interval '1 day',now()+interval '1 day');
 result:=public.anime_begin_plan_purchase(u,gen_random_uuid()); first_p:=(result->>'purchase_id')::uuid;
 result:=public.anime_confirm_plan_charge(first_p,'test',k||'first',20000,'PHP',clock_timestamp(),'rollback fixture');current_period:=(result->>'period_id')::uuid;
 update customer_catalog.paid_periods set activated_at=statement_timestamp()-interval '1 day',ends_at=statement_timestamp()+interval '29 days' where id=current_period;
 result:=public.anime_begin_plan_purchase(u,gen_random_uuid());future_p:=(result->>'purchase_id')::uuid;
 result:=public.anime_confirm_plan_charge(future_p,'test',k||'future',20000,'PHP',clock_timestamp(),'rollback fixture');future_period:=(result->>'period_id')::uuid;future_charge:=(result->>'charge_id')::uuid;
 unused_id:=public.anime_request_unused_refund(u,future_p);
 result:=public.anime_confirm_plan_charge(first_p,'test',k||'duplicate',20000,'PHP',clock_timestamp(),'rollback fixture');
 select r.id into strict dup_id from anime_billing.refunds r where r.charge_id=(result->>'charge_id')::uuid;
 perform set_config('request.jwt.claim.sub',u::text,true);
 begin perform public.anime_refund_workspace('requested',1);raise exception 'TEST FAIL subscriber read';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 result:=public.anime_refund_workspace('requested',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=unused_id::text and x->>'can_propose'='true') then raise exception 'Unused request missing';end if;
 begin perform public.anime_approve_plan_refund(future_charge,'unused_future',clock_timestamp(),'arbitrary decision','test');raise exception 'TEST FAIL bypass';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform public.anime_propose_routine_refund(unused_id,'test review of paid period');
 begin perform public.anime_review_routine_refund(unused_id,true,'test self approval');raise exception 'TEST FAIL self review';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if (select terminated_at from customer_catalog.paid_periods where id=future_period) is not null then raise exception 'Pending proposal terminated access';end if;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.anime_review_routine_refund(unused_id,true,'test independent finance');
 if (select terminated_at from customer_catalog.paid_periods where id=future_period) is distinct from (select activated_at from customer_catalog.paid_periods where id=future_period) then raise exception 'Future period not terminated';end if;
 if (select terminated_at from customer_catalog.paid_periods where id=current_period) is not null then raise exception 'Current access terminated';end if;
 if (select state from anime_billing.refunds where id=unused_id)<>'approved' then raise exception 'Approval missing';end if;
 begin perform public.anime_confirm_plan_refund(unused_id,'test',k||'future',k||'refund',19999,'PHP',clock_timestamp(),'test');raise exception 'TEST FAIL wrong amount';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 stamp:=clock_timestamp();
 perform public.anime_confirm_plan_refund(unused_id,'test',k||'future',k||'refund',20000,'PHP',stamp,'test provider evidence');
 perform public.anime_confirm_plan_refund(unused_id,'test',k||'future',k||'refund',20000,'PHP',stamp,'test provider evidence');
 if (select state from anime_billing.refunds where id=unused_id)<>'confirmed' then raise exception 'Confirmation missing';end if;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 perform public.anime_propose_routine_refund(dup_id,'test duplicate evidence');
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.anime_review_routine_refund(dup_id,true,'test independent finance');
 if (select terminated_at from customer_catalog.paid_periods where id=current_period) is not null then raise exception 'Duplicate refund terminated access';end if;
 result:=public.anime_refund_workspace('approved',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=dup_id::text and x->>'state'='approved') then raise exception 'Approved duplicate missing';end if;
 result:=public.anime_plan_receipts(u,1);
 if not exists(select 1 from jsonb_array_elements(result->'items') x cross join lateral jsonb_array_elements(x->'refunds') z where z->>'reason'='unused_future' and z->>'state'='confirmed') then raise exception 'Customer receipt missing';end if;
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(supplier,'licensor','[DEMO] Harbor Creative Studio','active') on conflict(user_id) do update set account_type='licensor',status='active',display_name=excluded.display_name;
 insert into public.supplier_relationships(user_id,supplier_type,invited_email,invited_by,status,accepted_at,completed_at) values(supplier,'licensor',(select email from auth.users where id=supplier),maker,'completed',now()-interval '2 days',now()-interval '1 day') returning id into relation_id;
 insert into public.supplier_applications(id,user_id,legal_name,contact_email,capability_statement,affirmed,status,reviewed_at) values(application_id,supplier,'[DEMO] Harbor Creative Studio',(select email from auth.users where id=supplier),'Synthetic sample rights and deliverables for Harbor Tales',true,'verified',now()) returning updated_at into application_stamp;
 insert into supply_work.qualifications(id,application_id,owner_id,supplier_role,application_revision,reviewer_id,evidence_ref,assessment) values(qualification_id,application_id,supplier,'licensor',application_stamp,reviewer,k,'Demo qualification only');
 insert into supply_work.items(id,owner_id,application_id,supplier_role,head,external_key) values(offer_id,supplier,application_id,'licensor',1,k);
 insert into supply_work.revisions(item_id,revision,state,title,fields,application_revision,qualification_id) values(offer_id,1,'submitted','[DEMO] Harbor Tales — Animated Series',jsonb_build_object('namespace',k,'external_id','harbor-tales','season','1','episodes','1','language','English','territories','PH','platform','Web','valid_from',(now()::date-1)::text,'valid_until',(now()::date+90)::text,'price_centavos',1000,'manifest','demo material','authority_claim','DEMO ONLY'),application_stamp,qualification_id);
 insert into public.supplier_messages(relationship_id,sender_user_id,sender_kind,body,created_at) values
 (relation_id,maker,'admin','[DEMO] Thank you for your interest in the Harbor Tales collection. Please send the episode rights scope and delivery schedule.',clock_timestamp()-interval '3 minutes'),
 (relation_id,supplier,'supplier','[DEMO] I have submitted the licensing offer. Could you confirm the requirements before we proceed?',clock_timestamp()-interval '2 minutes'),
 (relation_id,maker,'admin','[DEMO] Received. We will review the submitted evidence and confirm the next step.',clock_timestamp()-interval '1 minute');
 if (select count(*) from public.supplier_messages where relationship_id=relation_id)<>3 then raise exception 'Demo thread is not linked';end if;
 if not exists(select 1 from public.supplier_relationships where id=relation_id and user_id=supplier and last_sender_kind='admin' and last_message_at is not null) then raise exception 'Demo inbox metadata missing';end if;


 perform set_config('request.jwt.claim.sub',u::text,true);
 begin perform public.anime_supplier_overview();raise exception 'SUPPLIER TEST FAIL customer access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 begin perform public.anime_supplier_overview();raise exception 'SUPPLIER TEST FAIL staff access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 result:=public.anime_supplier_overview();
 if result->>'supplier_role'<>'licensor' or (result->>'submitted')::bigint<1 then raise exception 'Missing own submitted work %',result;end if;
 if (result->>'contracts')::bigint<>0 or (result->>'awaiting_transfer')::bigint<>0 then raise exception 'Other contract leaked %',result;end if;
 declare other_supplier uuid:=gen_random_uuid(); second_result jsonb;
 begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(other_supplier,k||'-other-supplier@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(other_supplier,'licensor','[DEMO] Other supplier','active') on conflict(user_id) do update set account_type=excluded.account_type,display_name=excluded.display_name,status=excluded.status;
 insert into public.supplier_relationships(user_id,supplier_type,invited_email,status) values(other_supplier,'licensor',k||'-other-supplier@example.invalid','completed');
 perform set_config('request.jwt.claim.sub',other_supplier::text,true);
 second_result:=public.anime_supplier_overview();
 if (second_result->>'submitted')::bigint<>0 or (second_result->>'contracts')::bigint<>0 or (second_result->>'awaiting_transfer')::bigint<>0 then raise exception 'Cross supplier leak %',second_result;end if;
 update public.portal_accounts set status='suspended' where user_id=other_supplier;
 begin perform public.anime_supplier_overview();raise exception 'SUPPLIER TEST FAIL suspended access';exception when insufficient_privilege then null;end;
 end;

 perform set_config('request.jwt.claim.sub',supplier::text,true);
 begin perform public.anime_customer_overview();raise exception 'CUSTOMER TEST FAIL supplier access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 begin perform public.anime_customer_overview();raise exception 'CUSTOMER TEST FAIL staff access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',u::text,true);
 result:=public.anime_customer_overview();
 if (result->>'orders')::bigint<1 then raise exception 'Own order history not connected %',result;end if;
 if (result->>'active_periods')::bigint<>1 then raise exception 'Active plan not connected %',result;end if;
 declare customer2 uuid:=gen_random_uuid(); z jsonb;
 begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(customer2,k||'-customer2@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(customer2,'subscriber','[DEMO] Other customer','active') on conflict(user_id) do update set account_type=excluded.account_type,status=excluded.status,display_name=excluded.display_name;
 perform set_config('request.jwt.claim.sub',customer2::text,true);
 z:=public.anime_customer_overview();
 if (z->>'orders')::bigint<>0 then raise exception 'Cross customer history leak %',z;end if;
 update public.portal_accounts set status='suspended' where user_id=customer2;
 begin perform public.anime_customer_overview();raise exception 'CUSTOMER TEST FAIL suspended access';exception when insufficient_privilege then null;end;
 end;
end $test$;
rollback;