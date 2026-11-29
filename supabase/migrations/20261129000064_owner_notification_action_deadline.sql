-- Preserve notification history/read receipts; expired Pending is not actionable.
-- Match acceptance's response deadline: requested_start_at must still be future.
create or replace function app_private.notification_events(p_actor uuid)
returns table(id uuid,booking_id uuid,event_status text,happened_at timestamptz,
  unit_name text,building_name text,service_name text,is_read boolean,actionable boolean)
language sql stable set search_path='' as $$
  select h.status_history_id,b.booking_id,h.new_status::text,h.changed_at,
    p.unit_name,p.building_name,s.name,(r.event_id is not null),
    ((b.provider_id=p_actor and b.current_status='Pending' and h.new_status='Pending'
      and b.requested_start_at>statement_timestamp()) or
     (b.owner_id=p_actor and b.current_status='Completed' and h.new_status='Completed' and
      not exists(select 1 from public.booking_review v where v.booking_id=b.booking_id)))
  from public.booking_status_history h join public.booking b on b.booking_id=h.booking_id
  join public.property p on p.property_id=b.property_id
  join public.service_type s on s.service_type_id=b.service_type_id
  left join app_private.notification_read r on r.user_id=p_actor and r.event_id=h.status_history_id
  where (b.owner_id=p_actor or b.provider_id=p_actor) and h.changed_by_user_id<>p_actor;
$$;
revoke all on function app_private.notification_events(uuid) from public,anon,authenticated,service_role;
