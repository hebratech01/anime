-- Slice 13F-B: DISPOSABLE OFFLINE TEST DATABASE ONLY, all migrations installed. This test replaces the verifier with an ephemeral key in a rollback transaction. Never execute against a live project.
begin;
do $test$
<<fixture>>
declare u uuid:=gen_random_uuid(); maker uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); first_p uuid; future_p uuid; current_period uuid; future_period uuid; unused_id uuid; dup_id uuid; future_charge uuid; k text:='rollback-'||gen_random_uuid()::text; result jsonb; key_value text; digest_value text; assessment uuid; owner_assessment uuid; owner_proposal uuid; packet jsonb; exact_amount bigint; owner_key text; claimed jsonb; confirm_stamp timestamptz; provider_ref_value text; charge_key text; provider_value text; test_keys pgsodium.crypto_sign_keypair; envelope jsonb; signed_at timestamptz; expires_epoch bigint; signature text; command_body jsonb; delivered jsonb; receipt_body jsonb; submission_digest text; command_id uuid; owner_id uuid:=gen_random_uuid(); test_project constant text:='brwxzsvecdlmnyxpvxdn';  stamp timestamptz;
begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(u,k||'u@example.invalid',now(),'{}','{}'),(maker,k||'m@example.invalid',now(),'{}','{}'),(reviewer,k||'r@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(u,'subscriber','Rollback fixture','active') on conflict(user_id) do update set account_type='subscriber',status='active';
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
 result:=public.anime_confirm_plan_charge(first_p,'test',k||'wrong',19999,'PHP',clock_timestamp(),'rollback wrong amount');
 select id::text into strict key_value from anime_billing.refunds where charge_id=(result->>'charge_id')::uuid;

 perform set_config('request.jwt.claim.sub',u::text,true);
 begin perform public.commercial_refund_exception_workspace('open',1);raise exception 'TEST FAIL customer queue';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 select commercial_work.refund_exception_digest(snapshot) into strict digest_value from commercial_work.refund_exception_source where source_key=key_value;
 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'key'=key_value and x->>'status'='unassessed' and x->>'can_assess'='true') then raise exception 'Exception queue missing %',result;end if;
 begin perform public.commercial_assess_refund_exception(key_value,'wrong','reconcile',k);raise exception 'TEST FAIL stale digest';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 begin perform public.commercial_assess_refund_exception(key_value,digest_value,'owner_review',k);raise exception 'TEST FAIL uncertainty bypass';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 assessment:=public.commercial_assess_refund_exception(key_value,digest_value,'reconcile',k);
 begin perform public.commercial_review_refund_exception(assessment,true,k);raise exception 'TEST FAIL self review';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_review_refund_exception(assessment,true,k);
 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'status'='reconciliation_required') then raise exception 'Assessment status missing %',result;end if;
 if (select state from anime_billing.refunds where id=key_value::uuid)<>'requested' then raise exception 'Assessment altered refund state';end if;


 -- Isolated fixture: existing unapplied requested duplicate is classified as ineligible.
 -- This exercises the narrow nonroutine path, not a provider or live service adjustment.
 update anime_billing.refunds set reason='ineligible' where id=dup_id and state='requested';
 owner_key:=dup_id::text;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 if commercial_work.refund_owner_amount('{"currency":"USD","recorded_refunded":"0","amount":"1000","reason":"refund_due"}'::jsonb) is not null then raise exception 'Foreign currency accepted';end if;
 if commercial_work.refund_owner_amount('{"currency":"PHP","recorded_refunded":"1","amount":"1000","reason":"refund_due"}'::jsonb) is not null then raise exception 'Prior refund accepted';end if;
 if commercial_work.refund_owner_amount('{"currency":"PHP","recorded_refunded":"0","amount":"1000","reason":"wrong_amount"}'::jsonb) is not null then raise exception 'Uncertain payment accepted';end if;
 select commercial_work.refund_exception_digest(snapshot),commercial_work.refund_owner_amount(snapshot)
 into strict digest_value,exact_amount from commercial_work.refund_exception_source where source_key=owner_key;
 if exact_amount is null or exact_amount<=0 then raise exception 'Fixture missing exact eligible amount';end if;
 owner_assessment:=public.commercial_assess_refund_exception(owner_key,digest_value,'owner_review',k);
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_review_refund_exception(owner_assessment,true,k);
 perform set_config('request.jwt.claim.sub',u::text,true);
 begin perform public.commercial_owner_refund_proposals(owner_assessment);raise exception 'TEST FAIL customer access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 begin perform public.commercial_propose_owner_refund(owner_assessment,exact_amount+1,k);raise exception 'TEST FAIL wrong amount';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 owner_proposal:=public.commercial_propose_owner_refund(owner_assessment,exact_amount,k);
 if commercial_work.refund_owner_packet(owner_proposal) is not null then raise exception 'Packet before exact review';end if;
 begin perform public.commercial_propose_owner_refund(owner_assessment,exact_amount,k);raise exception 'TEST FAIL duplicate proposal';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 begin perform public.commercial_review_owner_refund(owner_proposal,true,k);raise exception 'TEST FAIL self review';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_review_owner_refund(owner_proposal,true,k);
 packet:=commercial_work.refund_owner_packet(owner_proposal);
 if packet is null or packet->>'amount_centavos' is distinct from exact_amount::text or packet->>'source_digest' is distinct from digest_value
 or packet->>'department'<>'anime' or packet ?| array['order_id','charge','provider','source_key','evidence_ref','email'] then raise exception 'Incorrect minimized packet';end if;
 if packet::text like '%'||k||'%' then raise exception 'Raw fixture reference leaked';end if;
 if not commercial_work.refund_owner_current(owner_proposal) then raise exception 'Reviewed proposal not current';end if;
 if (select state from anime_billing.refunds where id=dup_id)<>'requested' then raise exception 'Proposal altered billing state';end if;

 -- Explicit finance disclosure, independent from the payment proposer.
 submission_digest:=commercial_work.refund_exception_digest(packet);
 if commercial_work.refund_owner_directory() @> jsonb_build_array(jsonb_build_object('id',owner_proposal)) then raise exception 'Packet disclosed prematurely';end if;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 begin perform public.commercial_submit_refund_owner(owner_proposal,submission_digest,k);raise exception 'TEST FAIL proposer disclosure';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 begin perform public.commercial_submit_refund_owner(owner_proposal,repeat('f',64),k);raise exception 'TEST FAIL wrong disclosure digest';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform public.commercial_submit_refund_owner(owner_proposal,submission_digest,k);
 perform public.commercial_submit_refund_owner(owner_proposal,submission_digest,k);
 if not commercial_work.refund_owner_directory() @> jsonb_build_array(jsonb_build_object('id',owner_proposal,'digest',submission_digest,'packet',packet)) then raise exception 'Exact directory missing';end if;

 -- Only ephemeral fixture key, never real signing material or external HTTP.
 test_keys:=pgsodium.crypto_sign_new_keypair();
 insert into department_transport.hq_verifier(project_ref,verify_key) values(test_project,test_keys.public)
 on conflict(project_ref) do update set verify_key=excluded.verify_key;
 signed_at:=clock_timestamp();expires_epoch:=floor(extract(epoch from signed_at+interval '90 seconds'))::bigint;
 envelope:=jsonb_build_object('version',1,'checked_at',signed_at,'command',null);
 signature:=encode(pgsodium.crypto_sign_detached(convert_to(concat_ws('|','loxada-owner-refund-v1',test_project,commercial_work.refund_exception_digest(envelope),expires_epoch),'UTF8'),test_keys.secret),'hex');
 if public.department_refund_owner_exchange(test_project,envelope,expires_epoch,repeat('0',128)) is not null then raise exception 'Invalid signature accepted';end if;
 if public.department_refund_owner_exchange('wrong-project',envelope,expires_epoch,signature) is not null then raise exception 'Wrong project accepted';end if;
 if public.department_refund_owner_exchange(test_project,envelope,expires_epoch-120,signature) is not null then raise exception 'Expired envelope accepted';end if;
 if public.department_refund_owner_exchange(test_project,envelope||jsonb_build_object('version',2),expires_epoch,signature) is not null then raise exception 'Tampered payload accepted';end if;
 if public.department_refund_owner_exchange(test_project,envelope,expires_epoch,
 encode(pgsodium.crypto_sign_detached(convert_to(concat_ws('|','loxada-owner-finance-v1',test_project,commercial_work.refund_exception_digest(envelope),expires_epoch),'UTF8'),test_keys.secret),'hex')) is not null then raise exception 'Procurement domain accepted';end if;
 delivered:=public.department_refund_owner_exchange(test_project,envelope,expires_epoch,signature);
 if delivered is null or not (delivered->'refunds' @> jsonb_build_array(jsonb_build_object('id',owner_proposal,'digest',submission_digest,'packet',packet))) then raise exception 'Signed directory missing';end if;
 -- Test malformed exact command via private applicator (trusted boundary simulation).
 command_body:=jsonb_build_object('version',1,'kind','exceptional_refund','department','anime','id',gen_random_uuid(),
 'proposal_id',owner_proposal,'submission_digest',submission_digest,'source_digest',packet->>'source_digest',
 'amount_centavos',(exact_amount+1)::text,'owner_id',owner_id,'owner_email_digest',repeat('f',64),
 'decision_ref',repeat('a',64),'evidence_review_digest',repeat('b',64),'approved',true,
 'apply_by',clock_timestamp()+interval '5 minutes','valid_until',clock_timestamp()+interval '1 hour');
 receipt_body:=commercial_work.apply_refund_owner_decision(command_body);
 if receipt_body->>'result'<>'rejected' then raise exception 'Wrong amount accepted';end if;
 command_body:=command_body||jsonb_build_object('id',gen_random_uuid(),'amount_centavos',exact_amount::text,'owner_email_digest',packet->>'requester');
 receipt_body:=commercial_work.apply_refund_owner_decision(command_body);
 if receipt_body->>'result'<>'rejected' then raise exception 'Conflicting Owner accepted';end if;
 command_id:=gen_random_uuid();
 command_body:=command_body||jsonb_build_object('id',command_id,'owner_email_digest',repeat('f',64));
 signed_at:=clock_timestamp();expires_epoch:=floor(extract(epoch from signed_at+interval '90 seconds'))::bigint;
 envelope:=jsonb_build_object('version',1,'checked_at',signed_at,'command',command_body);
 signature:=encode(pgsodium.crypto_sign_detached(convert_to(concat_ws('|','loxada-owner-refund-v1',test_project,commercial_work.refund_exception_digest(envelope),expires_epoch),'UTF8'),test_keys.secret),'hex');
 delivered:=public.department_refund_owner_exchange(test_project,envelope,expires_epoch,signature);
 receipt_body:=delivered->'receipt';
 if receipt_body->>'result' is distinct from 'applied' or receipt_body->>'id' is distinct from command_id::text then raise exception 'Decision receipt missing';end if;
 if (public.department_refund_owner_exchange(test_project,envelope,expires_epoch,signature)->'receipt') is distinct from receipt_body then raise exception 'Receipt replay changed';end if;
 begin perform commercial_work.apply_refund_owner_decision(command_body||jsonb_build_object('approved',false));raise exception 'TEST FAIL conflicting replay';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if commercial_work.refund_owner_directory() @> jsonb_build_array(jsonb_build_object('id',owner_proposal)) then raise exception 'Delivered case still offered';end if;
 if not exists(select 1 from jsonb_array_elements(public.commercial_refund_owner_exchange_status(owner_assessment)) s where s->>'id'=owner_proposal::text and s->>'status'='decision_delivered') then raise exception 'Missing delivered status';end if;
 if (select state from anime_billing.refunds where id=dup_id)<>'requested' then raise exception 'Decision changed billing state';end if;

 -- Owner approval alone cannot write cash or mark an Anime plan refund approved.
 begin perform public.anime_approve_plan_refund((select charge_id from anime_billing.refunds where id=dup_id),'ineligible',clock_timestamp(),k,k); raise exception 'TEST FAIL legacy writer bypass';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if has_function_privilege('authenticated','public.commercial_claim_exceptional_refund(uuid)','EXECUTE') or has_function_privilege('anon','public.commercial_claim_exceptional_refund(uuid)','EXECUTE') then raise exception 'Claim exposed to browser';end if;
 if (commercial_work.refund_execution_outcomes(jsonb_build_array(command_id))->0->>'status') is distinct from 'not_claimed' then raise exception 'Wrong unclaimed status';end if;
 claimed:=public.commercial_claim_exceptional_refund(command_id);
 if claimed->>'dispatch_key' is distinct from command_id::text or claimed->>'amount_centavos' is distinct from exact_amount::text then raise exception 'Invalid dispatch identity';end if;
 begin perform public.commercial_claim_exceptional_refund(command_id);raise exception 'TEST FAIL duplicate dispatch';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if (commercial_work.refund_execution_outcomes(jsonb_build_array(command_id))->0->>'status') is distinct from 'dispatch_claimed' then raise exception 'Wrong claimed status';end if;
 provider_value:=claimed->>'provider';charge_key:=claimed->>'charge';provider_ref_value:=k||'confirmed';confirm_stamp:=clock_timestamp();
  update commercial_work.delegation set valid_until=now()-interval '1 minute' where user_id=reviewer and scope='finance';
 -- A previously admitted transfer may be confirmed after grant revocation. No new dispatch.
 begin perform commercial_work.require_refund_execution(owner_key,exact_amount+1,provider_value,confirm_stamp,provider_ref_value,k);raise exception 'TEST FAIL wrong confirmation amount';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform public.anime_confirm_plan_refund(dup_id,provider_value,charge_key,provider_ref_value,exact_amount,'PHP',confirm_stamp,k);
 perform public.anime_confirm_plan_refund(dup_id,provider_value,charge_key,provider_ref_value,exact_amount,'PHP',confirm_stamp,k);
 if (select state from anime_billing.refunds where id=dup_id)<>'confirmed' then raise exception 'Refund not confirmed';end if;
 if (select count(*) from commercial_work.refund_execution_receipt where refund_execution_receipt.command_id=fixture.command_id)<>1 then raise exception 'Receipt count wrong';end if;
 if (commercial_work.refund_execution_outcomes(jsonb_build_array(command_id))->0->>'status') is distinct from 'provider_confirmed' then raise exception 'Final outcome missing';end if;

 if not exists(select 1 from jsonb_array_elements(public.commercial_refund_owner_exchange_status(owner_assessment)) s where s->>'id'=owner_proposal::text and s->>'status'='decision_stale') then raise exception 'Expired local delegation did not invalidate decision';end if;

 if commercial_work.refund_owner_current(owner_proposal) or commercial_work.refund_owner_packet(owner_proposal) is not null then raise exception 'Expired authority left packet active';end if;

 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'status'='authority_changed') then raise exception 'Expired review authority not reflected';end if;
 result:=public.commercial_refund_exception_workspace('history',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'review_evidence'=k) then raise exception 'Review evidence absent';end if;
end $test$;
rollback;