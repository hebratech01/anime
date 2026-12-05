-- Source migration ordered after 20261205180000_xendit_test_checkout_bridge.
-- Applied on the hosted school database as 20261205110548_anime_xendit_recovery_snapshot.
create function public.anime_xendit_recovery_snapshot(p_actor uuid,p_purchase uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('state',p.state,'request_id',case when p.state='pending' then s.session_id end,'amount_centavos',case when p.state='pending' then s.amount_centavos end)
 from anime_billing.purchases p
 left join payment_bridge.checkout_sessions s on s.order_id=p.id and s.provider='xendit' and not s.live
 where p.id=p_purchase and p.subscriber=p_actor and anime_playback.is_subscriber(p_actor)
$$;
revoke all on function public.anime_xendit_recovery_snapshot(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.anime_xendit_recovery_snapshot(uuid,uuid) to service_role;
