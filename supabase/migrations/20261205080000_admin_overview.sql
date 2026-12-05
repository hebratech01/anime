-- Slice 12A: role-gated operational overview using existing work queues.
create function public.anime_admin_overview()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare settlements jsonb; rights jsonb;
begin
 perform commercial_work.admin();
 settlements:=public.commercial_settlement_workspace('all',1,null)->'summary';
 rights:=public.anime_rights_workspace(30,'attention',1)->'summary';
 return jsonb_build_object(
 'observed_at',statement_timestamp(),
 'pending_applications',(select count(*) from public.supplier_applications where status='pending'),
 'needs_info_applications',(select count(*) from public.supplier_applications where status='needs_info'),
 'accepted_invitations',(select count(*) from public.supplier_relationships where status='accepted'),
 'unread_conversations',(select count(*) from public.supplier_relationships where status in ('invited','discussing','accepted','completed') and last_sender_kind='supplier' and last_message_at is not null and (admin_read_at is null or admin_read_at<last_message_at)),
 'submitted_items',(select count(*) from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head where r.state='submitted'),
 'deliveries_to_review',(select count(*) from commercial_work.delivery d join commercial_work.contract c on c.request_id=d.request_id where not exists(select 1 from commercial_work.acceptance a where a.delivery_id=d.id)),
 'settlements_to_transfer',(settlements->>'transfer_count')::bigint,
 'settlements_to_reconcile',(settlements->>'reconciliation_count')::bigint,
 'settlement_mismatches',(settlements->>'mismatch_count')::bigint,
 'refunds_requested',(select count(*) from anime_billing.refunds where state='requested'),
 'refunds_approved',(select count(*) from anime_billing.refunds where state='approved'),
 'rights_attention',(rights->>'attention')::bigint,
 'rights_expiring',(rights->>'expiring')::bigint,
 'media_unavailable',(rights->>'media_unavailable')::bigint);
end $$;
revoke all on function public.anime_admin_overview() from public,anon,authenticated,service_role;
grant execute on function public.anime_admin_overview() to authenticated;
