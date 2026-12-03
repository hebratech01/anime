-- Read-only authorized analytics. No changes to financial release authority.
create or replace function public.anime_bi_closed_months()
returns table(month text,coverage text,value text)
language plpgsql stable security definer set search_path='' as $$
declare m date; rec department_transport.finance_release; packet jsonb;
begin
 if not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=auth.uid() and s.role='dept_admin' and u.email_confirmed_at is not null) then raise insufficient_privilege; end if;
 for m in select (date_trunc('month',statement_timestamp() at time zone 'Asia/Manila') - make_interval(months=>n))::date from generate_series(6,1,-1) n loop
  month:=to_char(m,'YYYY-MM-DD'); coverage:='unavailable'; value:=null;
  select f.* into rec from department_transport.finance_release f where f.month=m order by f.revision desc limit 1;
  if found then
   packet:=department_transport.approved_finance_month(m,rec.revision,rec.digest);
   if packet->>'coverage'='no_data' then coverage:='verified'; value:='0';
   elsif packet->>'coverage'='released' and jsonb_array_length(packet->'rows')=1 and (packet->'rows'->0->>'paid_period_starts')~'^[0-9]+$' then
    coverage:='verified';value:=packet->'rows'->0->>'paid_period_starts';
   end if;
  end if;
  return next;
 end loop;
end $$;
revoke all on function public.anime_bi_closed_months() from public,anon,authenticated,service_role;
grant execute on function public.anime_bi_closed_months() to authenticated;
