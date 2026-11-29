-- All fixtures roll back. Never changes existing users, bookings or receipts.
begin;
insert into auth.users(id,email) values
 ('70000000-0000-4000-8000-000000000001','owner@conflict.invalid'),
 ('70000000-0000-4000-8000-000000000002','provider@conflict.invalid'),
 ('70000000-0000-4000-8000-000000000003','other-owner@conflict.invalid'),
 ('70000000-0000-4000-8000-000000000004','outsider@conflict.invalid');
insert into public.user_account(user_id,email,role,account_status)
 select id,email,case when right(id::text,1) in('2','4') then 'provider' else 'owner' end::public.account_type,'active'
 from auth.users where email like '%@conflict.invalid';
insert into public.provider_profile(provider_id,service_area,service_origin_address,hourly_rate,approval_status)
 values('70000000-0000-4000-8000-000000000002','Kuala Lumpur','Review origin',40,'approved');
insert into public.provider_capability(provider_id,service_type_id)
 select '70000000-0000-4000-8000-000000000002',service_type_id from public.service_type where name='Standard cleaning';
insert into app_private.provider_location(provider_id,area_ids,origin_snapshot)
 values('70000000-0000-4000-8000-000000000002',array['my-kl'],'Review origin');
insert into public.provider_weekly_slot(provider_id,weekday,start_time,end_time)
 select '70000000-0000-4000-8000-000000000002',d,'08:00','18:00' from generate_series(1,7)d;
insert into public.property(property_id,owner_id,unit_name,building_name,address,cleaning_window_start,cleaning_window_end)
 select ('70000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,
 case when n=10 then '70000000-0000-4000-8000-000000000001' else '70000000-0000-4000-8000-000000000003' end::uuid,
 'C-301','Conflict Residence','Synthetic address','08:00','18:00' from generate_series(10,11)n;
insert into app_private.property_location(property_id,area_id,address_snapshot)
 select property_id,'my-kl',address from public.property where property_id::text like '70000000%';
insert into public.booking(booking_id,owner_id,provider_id,property_id,service_type_id,
 requested_start_at,requested_end_at,current_status,quote_currency,quote_basis,quoted_rate,quoted_amount,quoted_duration_minutes,instructions)
 select ('70000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,
 case when n=20 then '70000000-0000-4000-8000-000000000001' else '70000000-0000-4000-8000-000000000003' end::uuid,
 '70000000-0000-4000-8000-000000000002',
 case when n=20 then '70000000-0000-4000-8000-000000000010' else '70000000-0000-4000-8000-000000000011' end::uuid,s.service_type_id,
 (((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3)+case when n=20 then time '09:00' else time '10:00' end) at time zone 'Asia/Kuala_Lumpur',
 (((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3)+case when n=20 then time '11:00' else time '12:00' end) at time zone 'Asia/Kuala_Lumpur',
 case when n=20 then 'Pending' else 'Accepted' end::public.booking_status_enum,'MYR','hourly',40,80,120,'Keep the bedroom instructions'
 from generate_series(20,21)n cross join public.service_type s where s.name='Standard cleaning';
select set_config('conflict.before.confirmed',(select to_jsonb(b)::text from public.booking b where booking_id='70000000-0000-4000-8000-000000000021'),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000001',true);
do $$begin
 begin perform public.decline_pending_booking('70000000-0000-4000-8000-000000000020','Time unavailable');raise exception 'Owner declined as Provider';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000004',true);
do $$begin
 begin perform public.decline_pending_booking('70000000-0000-4000-8000-000000000020','Time unavailable');raise exception 'Outsider declined';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;begin
 r:=public.accept_pending_booking('70000000-0000-4000-8000-000000000020');
 assert r->>'reason'='slot_conflict',r::text;
 assert public.booking_cards_by_ids(array['70000000-0000-4000-8000-000000000020'::uuid])->0->>'current_status'='Pending';
 begin perform public.decline_pending_booking('70000000-0000-4000-8000-000000000020','');raise exception 'Blank reason accepted';exception when invalid_parameter_value then null;end;
 r:=public.decline_pending_booking('70000000-0000-4000-8000-000000000020','Time unavailable');
 assert r->>'status'='Declined' and not(r->>'reused')::boolean;
 r:=public.decline_pending_booking('70000000-0000-4000-8000-000000000020','Time unavailable');
 assert (r->>'reused')::boolean;
 begin perform public.decline_pending_booking('70000000-0000-4000-8000-000000000021','Time unavailable');raise exception 'Confirmed booking declined';exception when sqlstate 'PT409' then null;end;
end$$;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb; event_id uuid; fresh jsonb;start_at timestamptz; service uuid;begin
 r:=public.page_my_notifications('action');
 assert jsonb_array_length(r->'items')=1;
 assert r->'items'->0->>'event_status'='Declined' and r->'items'->0->>'change_reason'='Time unavailable';
 event_id:=(r->'items'->0->>'id')::uuid;
 assert public.read_my_notifications(array[event_id])=1;
 assert public.read_my_notifications(array[event_id])=0;
 assert public.booking_cards_by_ids(array['70000000-0000-4000-8000-000000000020'::uuid])->0->>'decline_reason'='Time unavailable';
 select service_type_id into service from public.service_type where name='Standard cleaning';
 start_at:=((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3+time '14:00') at time zone 'Asia/Kuala_Lumpur';
 fresh:=public.create_pending_booking('70000000-0000-4000-8000-000000000090','70000000-0000-4000-8000-000000000002',
  '70000000-0000-4000-8000-000000000010',service,start_at,start_at+interval '2 hours',80,'hourly','Keep the bedroom instructions');
 assert (fresh->>'created')::boolean,fresh::text;
 assert fresh->>'booking_id'<>'70000000-0000-4000-8000-000000000020';
 assert public.booking_cards_by_ids(array['70000000-0000-4000-8000-000000000020'::uuid])->0->>'current_status'='Declined';
 perform set_config('conflict.new.booking',fresh->>'booking_id',true);
end$$;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000003',true);
do $$begin
 assert jsonb_array_length(public.booking_cards_by_ids(array['70000000-0000-4000-8000-000000000020'::uuid]))=0;
 assert not exists(select 1 from jsonb_array_elements(public.page_my_notifications()->'items') x where x->>'booking_id'='70000000-0000-4000-8000-000000000020');
end$$;
reset role;
do $$begin
 assert (select count(*) from public.booking_status_history where booking_id='70000000-0000-4000-8000-000000000020' and new_status='Declined')=1;
 assert current_setting('conflict.before.confirmed')::jsonb=(select to_jsonb(b) from public.booking b where booking_id='70000000-0000-4000-8000-000000000021');
 assert (select current_status='Pending' and instructions='Keep the bedroom instructions' from public.booking where booking_id=current_setting('conflict.new.booking')::uuid);
 assert not has_function_privilege('anon','public.decline_pending_booking(uuid,text)','execute');
end$$;
rollback;
