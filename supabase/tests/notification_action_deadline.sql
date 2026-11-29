-- Disposable fixtures with rollback. History and read receipts must remain intact.
begin;
insert into auth.users(id,email) values
 ('64000000-0000-4000-8000-000000000001','owner@notification.invalid'),
 ('64000000-0000-4000-8000-000000000002','provider@notification.invalid'),
 ('64000000-0000-4000-8000-000000000003','foreign@notification.invalid');
insert into public.user_account(user_id,email,role) select id,email,
 case when id='64000000-0000-4000-8000-000000000002' then 'provider' else 'owner' end::public.account_type
 from auth.users where email like '%@notification.invalid';
insert into public.provider_profile(provider_id,service_area,service_origin_address,hourly_rate,approval_status)
 values('64000000-0000-4000-8000-000000000002','Synthetic area','Synthetic origin',40,'approved');
insert into public.property(property_id,owner_id,unit_name,building_name,address)
 values('64000000-0000-4000-8000-000000000010','64000000-0000-4000-8000-000000000001','B-01-01','Synthetic building','Synthetic address');
insert into public.service_type(service_type_id,name) values('64000000-0000-4000-8000-000000000011','Notification fixture');
insert into public.booking(booking_id,owner_id,provider_id,property_id,service_type_id,
 requested_start_at,requested_end_at,current_status)
 select ('64000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,
 '64000000-0000-4000-8000-000000000001','64000000-0000-4000-8000-000000000002',
 '64000000-0000-4000-8000-000000000010','64000000-0000-4000-8000-000000000011',
 case when n=20 then statement_timestamp()-interval '1 day' when n=21 then statement_timestamp()
  else statement_timestamp()+interval '1 day' end,
 case when n=20 then statement_timestamp()-interval '1 day' when n=21 then statement_timestamp()
  else statement_timestamp()+interval '1 day' end+interval '2 hours',
 case when n=23 then 'Completed' else 'Pending' end::public.booking_status_enum
 from generate_series(20,23)n;
insert into public.booking_status_history(booking_id,changed_by_user_id,new_status)
 values('64000000-0000-4000-8000-000000000023','64000000-0000-4000-8000-000000000002','Completed');
select set_config('test.notification.before',(select jsonb_agg(to_jsonb(h) order by status_history_id)::text
 from public.booking_status_history h where booking_id::text like '64000000%'),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','64000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;expiry_id uuid;future_id uuid;begin
 r:=public.page_my_notifications('all');
 assert (r->>'total_count')::int=4 and (r->>'unread_count')::int=4 and (r->>'action_count')::int=1;
 assert (select bool_and(not (x->>'actionable')::boolean) from jsonb_array_elements(r->'items') x
  where x->>'booking_id' in ('64000000-0000-4000-8000-000000000020','64000000-0000-4000-8000-000000000021'));
 select (x->>'id')::uuid into expiry_id from jsonb_array_elements(r->'items') x
  where x->>'booking_id'='64000000-0000-4000-8000-000000000020';
 select (x->>'id')::uuid into future_id from jsonb_array_elements(r->'items') x
  where x->>'booking_id'='64000000-0000-4000-8000-000000000022';
 assert public.read_my_notifications(array[expiry_id])=1;
 assert (public.page_my_notifications('unread')->>'total_count')::int=4;
 assert (public.page_my_notifications('unread')->>'unread_count')::int=3;
 r:=public.page_my_notifications('action');
 assert jsonb_array_length(r->'items')=1 and r->'items'->0->>'booking_id'='64000000-0000-4000-8000-000000000022';
 -- A previously issued snapshot cannot make an expired request actionable again.
 assert jsonb_array_length(public.page_my_notifications('action',20,null,null,now())->'items')<=1;
 assert public.read_my_notifications(array[future_id])=1;
 assert jsonb_array_length(public.page_my_notifications('action')->'items')=1;
end$$;
select set_config('request.jwt.claim.sub','64000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb;begin
 r:=public.page_my_notifications('action');
 assert (r->>'action_count')::int=1 and jsonb_array_length(r->'items')=1;
 assert r->'items'->0->>'event_status'='Completed';
end$$;
select set_config('request.jwt.claim.sub','64000000-0000-4000-8000-000000000003',true);
do $$begin assert jsonb_array_length(public.page_my_notifications('all')->'items')=0;end$$;
reset role;
do $$begin
 assert current_setting('test.notification.before')::jsonb=(select jsonb_agg(to_jsonb(h) order by status_history_id)
  from public.booking_status_history h where booking_id::text like '64000000%');
 assert not has_function_privilege('authenticated','app_private.notification_events(uuid)','EXECUTE');
 assert not has_function_privilege('anon','public.page_my_notifications(text,integer,timestamptz,uuid,timestamptz)','EXECUTE');
 assert (select count(*) from app_private.notification_read where user_id='64000000-0000-4000-8000-000000000002')=2;
end$$;
rollback;
