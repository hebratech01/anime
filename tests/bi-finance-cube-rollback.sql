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
 begin perform public.anime_bi_finance_cube();raise exception 'CUBE TEST FAIL customer access';exception when insufficient_privilege then null;end;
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
 -- History uses actual source records; no precomputed dashboard values.
 declare base_month date:=(date_trunc('month',now() at time zone 'Asia/Manila')::date-interval '6 months')::date; month_key date; closed_day date; start_at timestamptz; until_at timestamptz; previous_end timestamptz[]:=array_fill(null::timestamptz,array[15]); people uuid[]:=array[]::uuid[]; person uuid; j integer; i integer; ref text; packet jsonb; hist_order uuid; hist_quote uuid; hist_line uuid; hist_alloc uuid; hist_period uuid; hist_vol uuid; hist_edition uuid; 
 begin
 for j in 1..15 loop
  person:=gen_random_uuid();
  if current_setting('loxada.demo.persist',true)='on' then
   select id into strict person from auth.users where email='demo-anime-history-'||lpad(j::text,2,'0')||'@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
  else
   insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(person,k||'-history-'||j||'@example.invalid',now(),'{}','{}');
  end if;
  insert into public.portal_accounts(user_id,account_type,display_name,status) values(person,'subscriber','[DEMO] Harbor customer '||lpad(j::text,2,'0'),'active') on conflict(user_id) do update set account_type='subscriber',display_name=excluded.display_name,status='active';
  people:=array_append(people,person);
 end loop;
 for i in 0..5 loop
  month_key:=(base_month+make_interval(months=>i))::date;
  start_at:=(month_key+interval '1 day') at time zone 'Asia/Manila';
  for j in 1..10+i loop
   person:=people[j];ref:=k||'-history-'||i||'-'||j;hist_order:=gen_random_uuid();
   until_at:=greatest(start_at,previous_end[j])+interval '720 hours';
   hist_period:=gen_random_uuid();
   insert into customer_catalog.paid_periods(id,user_id,payment_evidence_ref,activation_ref,activated_at,ends_at) values(hist_period,person,ref,ref,greatest(start_at,previous_end[j]),until_at);
   insert into anime_billing.purchases(id,subscriber,request_key,created_at,expected_start,state,confirmed_start,confirmed_end,period_id) values(hist_order,person,gen_random_uuid(),start_at-interval '1 minute',greatest(start_at,previous_end[j]),'paid',greatest(start_at,previous_end[j]),until_at,hist_period);
   insert into anime_billing.charges(purchase_id,provider,charge_ref,amount,currency,confirmed_at,verification_ref,applied) values(hist_order,'demo',ref,20000,'PHP',start_at-interval '1 minute',ref,true);
   previous_end[j]:=until_at;
  end loop;
  packet:=department_transport.finance_month_candidate(month_key,1,statement_timestamp());
  if packet is null or packet->>'coverage'<>'released' then raise exception 'Demo month % did not release: %',month_key,packet;end if;
  if (packet->'rows'->0->>'paid_period_starts')::integer<>10+i then raise exception 'Subscription source reconciliation mismatch %',packet;end if;
 end loop;
 end;
 declare m date:=(date_trunc('month',now() at time zone 'Asia/Manila')-interval '6 months')::date; packet jsonb; digest text; cutoff timestamptz:=statement_timestamp(); v jsonb;
 begin
 perform set_config('request.jwt.claim.sub',u::text,true);
 begin perform public.anime_bi_closed_months();raise exception 'BI TEST FAIL customer access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 v:=public.anime_bi_closed_months();
 if jsonb_array_length(v)<>6 or v->0->>'status'<>'not_approved' or v->0->>'value' is not null then raise exception 'Missing approval not distinguished %',v;end if;
 packet:=department_transport.finance_month_candidate(m,1,cutoff);
 digest:=encode(sha256(convert_to(packet::text,'UTF8')),'hex');
 insert into department_transport.finance_release(month,revision,through_time,digest,reconciliation_ref,disclosure_ref,approved_from,expires_at,approved_by) values(m,1,cutoff,digest,'rollback only','rollback only',now()-interval '1 minute',now()+interval '1 day',maker);
 v:=public.anime_bi_finance_cube();
 if v->0->>'status'<>'released' or v->0->'rows'->0->>'paid_period_starts'<>'10' or jsonb_typeof(v->0->'rows'->0->'paid_period_starts')<>'string' then raise exception 'Cube exact row mismatch %',v;end if;
 v:=public.anime_bi_closed_months();
 if v->0->>'status'<>'verified' or v->0->>'value'<>'10' then raise exception 'Approved exact source total mismatch %',v;end if;
 update department_transport.finance_release set expires_at=now()-interval '1 second' where month=m and revision=1;
 v:=public.anime_bi_closed_months();
 if v->0->>'status'<>'expired' or v->0->>'value' is not null then raise exception 'Expired value leaked';end if;
 update department_transport.finance_release set expires_at=now()+interval '1 day',digest=repeat('0',64) where month=m and revision=1;
 v:=public.anime_bi_closed_months();
 if v->0->>'status'<>'source_changed' or v->0->>'value' is not null then raise exception 'Changed source value leaked';end if;
 update department_transport.finance_release set revoked_at=now(),withdrawn_by=maker where month=m and revision=1;
 v:=public.anime_bi_finance_cube();
 if v->0->>'status'<>'withdrawn' or v->0->'rows'<>'[]'::jsonb then raise exception 'Withdrawn cube facts leaked';end if;
 v:=public.anime_bi_closed_months();
 if v->0->>'status'<>'withdrawn' or v->0->>'value' is not null then raise exception 'Withdrawn value leaked';end if;
 end;
end $test$;
rollback;