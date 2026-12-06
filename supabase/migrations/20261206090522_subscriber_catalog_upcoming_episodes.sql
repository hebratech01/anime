CREATE OR REPLACE FUNCTION public.department_customer_catalog(p_actor uuid, p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'label', 'Season ' || season_number || ' · Episode ' || episode_number) order by title, id)
    from (
      select * from customer_catalog.listings
      where visible_from <= statement_timestamp()
        and (visible_until is null or visible_until > statement_timestamp())
        and (withdrawn_at is null or withdrawn_at > statement_timestamp())
        
        and (coalesce(btrim(p_query),'') = '' or strpos(lower(title),lower(btrim(p_query))) > 0)
      order by title,id limit 25 offset ((p_page - 1) * 24)
    ) page
  ), '[]'::jsonb), 'upcoming', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title',title,'label','Season ' || season_number || ' · Episode ' || episode_number,'release_at',visible_from) order by visible_from,title,id) from (select * from customer_catalog.listings where visible_from > statement_timestamp() and visible_from <= statement_timestamp()+interval '90 days' and (visible_until is null or visible_until>visible_from) and (withdrawn_at is null or withdrawn_at>visible_from) and (coalesce(btrim(p_query),'')='' or strpos(lower(title),lower(btrim(p_query)))>0) order by visible_from,title,id limit 24) scheduled),'[]'::jsonb), 'access', (select case when count(*) > 1 then jsonb_build_object('state','unavailable')
      when count(*) = 1 then jsonb_build_object('state','active','endsAt',min(ends_at))
      else jsonb_build_object('state','inactive') end
    from customer_catalog.paid_periods e
    where e.user_id = p_actor and e.activated_at <= statement_timestamp()
      and e.ends_at > statement_timestamp() and (e.terminated_at is null or e.terminated_at > statement_timestamp())))
  where p_page between 1 and 100000 and length(coalesce(p_query,'')) <= 100
    and exists (select 1 from public.portal_accounts a where a.user_id = p_actor
      and a.account_type = 'subscriber' and a.status = 'active')
    and not exists (select 1 from public.staff_roles s where s.user_id = p_actor)
$function$
;;
