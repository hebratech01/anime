-- Direct signup creates an applicant identity and its local conversation.
-- Supplier approval and qualification remain independent checks.
create or replace function public.create_department_portal_account()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
 requested text := new.raw_user_meta_data ->> 'requested_portal_role';
 account_kind text := case when requested in ('licensor') and new.invited_at is null
   then requested else 'subscriber' end;
 member_name text := coalesce(nullif(btrim(new.raw_user_meta_data ->> 'display_name'),''),'Subscriber');
 created uuid;
begin
 if char_length(member_name)<2 or char_length(member_name)>80 then member_name:='Member'; end if;
 insert into public.portal_accounts(user_id,account_type,display_name)
 values(new.id,account_kind,member_name)
 on conflict(user_id) do nothing returning user_id into created;
 if created is not null and account_kind in ('licensor')
   and char_length(coalesce(new.email,'')) between 3 and 254 then
   insert into public.supplier_relationships(user_id,supplier_type,invited_email,status,completed_at)
   values(created,account_kind,new.email,'completed',statement_timestamp())
   on conflict (user_id) do nothing;
 end if;
 return new;
end $$;

-- Keep the customer identity and entitlement keys. A supplier relationship records
-- a requested local role, and only a verified application activates supply work.
create or replace function public.begin_customer_supplier_application(p_actor uuid,p_kind text)
returns text language plpgsql security definer set search_path='' as $$
declare
  person_email text;
  existing public.supplier_relationships;
begin
  if p_kind is null or p_kind not in ('licensor') then return 'invalid'; end if;
  select u.email into person_email from public.portal_accounts a join auth.users u on u.id=a.user_id
    where a.user_id=p_actor and a.account_type='subscriber' and a.status='active'
      and u.email_confirmed_at is not null
      and not exists(select 1 from public.staff_roles s where s.user_id=p_actor)
    for update of a;
  if person_email is null then return 'denied'; end if;
  insert into public.supplier_relationships(user_id,supplier_type,invited_email,status,completed_at)
    values(p_actor,p_kind,person_email,'completed',statement_timestamp())
    on conflict(user_id) do nothing;
  select * into existing from public.supplier_relationships where user_id=p_actor;
  return case when existing.supplier_type=p_kind and existing.status='completed' then 'ready' else 'existing' end;
end $$;
revoke all on function public.begin_customer_supplier_application(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.begin_customer_supplier_application(uuid,text) to service_role;

