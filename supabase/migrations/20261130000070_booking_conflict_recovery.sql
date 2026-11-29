-- Explicit Provider decision after an availability conflict, not automatic decline.
create function public.decline_pending_booking(p_booking_id uuid,p_reason text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); b public.booking%rowtype; provider uuid; reason text:=nullif(btrim(p_reason),'');
begin
 if actor is null or not exists(select 1 from public.user_account where user_id=actor and role='provider' and account_status='active') then
  raise exception 'Active Provider required' using errcode='42501';end if;
 if reason is null or length(reason) not between 3 and 300 then
  raise exception 'Choose a decline reason of 3 to 300 characters' using errcode='22023';end if;
 select provider_id into provider from public.booking where booking_id=p_booking_id;
 if provider is distinct from actor then raise exception 'Assigned Provider required' using errcode='42501';end if;
 -- Match existing acceptance/transition lock order.
 perform 1 from public.provider_profile where provider_id=provider for update;
 select * into b from public.booking where booking_id=p_booking_id for update;
 if b.current_status='Declined' and exists(select 1 from public.booking_status_history h
  where h.booking_id=b.booking_id and h.new_status='Declined' and h.changed_by_user_id=actor and h.change_reason=reason) then
  return jsonb_build_object('status','Declined','reused',true);end if;
 if b.current_status<>'Pending' or b.requested_start_at<=clock_timestamp() then
  raise exception 'Request changed or expired. Refresh before responding.' using errcode='PT409';end if;
 return public.transition_booking(p_booking_id,'Declined',reason)||jsonb_build_object('reused',false);
end;$$;
revoke all on function public.decline_pending_booking(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.decline_pending_booking(uuid,text) to authenticated;

-- Reasons are participant-only. No conflicting booking or other Owner is exposed.
create or replace function public.booking_cards_by_ids(p_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare rows jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_ids is null or cardinality(p_ids) not between 1 and 50 then
  raise exception 'Request 1 to 50 IDs' using errcode='22023';end if;
 select coalesce(jsonb_agg(to_jsonb(b)||jsonb_build_object('unit_name',p.unit_name,
  'building_name',p.building_name,'property_address',p.address,'service_name',s.name,
  'decline_reason',(select h.change_reason from public.booking_status_history h
   where h.booking_id=b.booking_id and h.new_status='Declined' and h.changed_by_user_id=b.provider_id
   order by h.changed_at desc,h.status_history_id desc limit 1))),'[]'::jsonb) into rows
 from public.booking b join public.property p using(property_id) join public.service_type s using(service_type_id)
 where b.booking_id=any(p_ids) and (b.owner_id=auth.uid() or b.provider_id=auth.uid());
 return rows;
end;$$;
revoke all on function public.booking_cards_by_ids(uuid[]) from public,anon,authenticated,service_role;
grant execute on function public.booking_cards_by_ids(uuid[]) to authenticated;

create or replace function app_private.notification_events(p_actor uuid)
returns table(id uuid,booking_id uuid,event_status text,happened_at timestamptz,
 unit_name text,building_name text,service_name text,is_read boolean,actionable boolean)
language sql stable set search_path='' as $$
 select h.status_history_id,b.booking_id,h.new_status::text,h.changed_at,
  p.unit_name,p.building_name,s.name,(r.event_id is not null),
  ((b.provider_id=p_actor and b.current_status='Pending' and h.new_status='Pending' and b.requested_start_at>statement_timestamp()) or
   (b.owner_id=p_actor and b.current_status='Declined' and h.new_status='Declined') or
   (b.owner_id=p_actor and b.current_status='Completed' and h.new_status='Completed' and
    not exists(select 1 from public.booking_review v where v.booking_id=b.booking_id)))
 from public.booking_status_history h join public.booking b on b.booking_id=h.booking_id
 join public.property p on p.property_id=b.property_id join public.service_type s on s.service_type_id=b.service_type_id
 left join app_private.notification_read r on r.user_id=p_actor and r.event_id=h.status_history_id
 where (b.owner_id=p_actor or b.provider_id=p_actor) and h.changed_by_user_id<>p_actor;
$$;
revoke all on function app_private.notification_events(uuid) from public,anon,authenticated,service_role;

create or replace function public.page_my_notifications(p_filter text default 'all',p_limit integer default 20,
 p_before_at timestamptz default null,p_before_id uuid default null,p_as_of timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();as_of_time timestamptz;result jsonb;
begin
 if actor is null or not exists(select 1 from public.user_account where user_id=actor) then
  raise exception 'Authentication required' using errcode='42501';end if;
 if p_filter is null or p_filter not in('all','unread','action') or p_limit is null or p_limit not between 1 and 50
  or ((p_before_at is null)<>(p_before_id is null)) then
  raise exception 'Invalid notification page' using errcode='22023';end if;
 as_of_time:=least(coalesce(p_as_of,statement_timestamp()),statement_timestamp());
 with eligible as materialized (
  select * from app_private.notification_events(actor) where happened_at<=as_of_time
 ),candidates as materialized (
  select * from eligible where (p_filter='all' or(p_filter='unread' and not is_read)or(p_filter='action' and actionable))
   and(p_before_at is null or(happened_at,id)<(p_before_at,p_before_id))
  order by happened_at desc,id desc limit p_limit+1
 ),visible as materialized (
  select * from candidates order by happened_at desc,id desc limit p_limit
 ) select jsonb_build_object('recipient_id',actor,'as_of',as_of_time,'filter',p_filter,
  'total_count',(select count(*) from eligible),'unread_count',(select count(*) from eligible where not is_read),
  'action_count',(select count(*) from eligible where actionable),
  'items',coalesce((select jsonb_agg(to_jsonb(v)||jsonb_build_object('change_reason',
   (select h.change_reason from public.booking_status_history h where h.status_history_id=v.id))
   order by happened_at desc,id desc) from visible v),'[]'::jsonb),
  'next_cursor',case when(select count(*) from candidates)>p_limit then
   (select jsonb_build_object('timestamp',happened_at,'id',id) from visible order by happened_at,id limit 1)end) into result;
 return result;
end;$$;
revoke all on function public.page_my_notifications(text,integer,timestamptz,uuid,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.page_my_notifications(text,integer,timestamptz,uuid,timestamptz) to authenticated;
notify pgrst,'reload schema';
