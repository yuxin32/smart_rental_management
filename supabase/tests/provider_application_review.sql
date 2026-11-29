-- Disposable accounts and rollback only; also safe to execute as one transaction
-- against Staging for verification. No existing application is reviewed.
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('69000000-0000-4000-8000-000000000001','admin@review.invalid',now()),
 ('69000000-0000-4000-8000-000000000002','provider@review.invalid',now()),
 ('69000000-0000-4000-8000-000000000003','owner@review.invalid',now()),
 ('69000000-0000-4000-8000-000000000004','other@review.invalid',now()),
 ('69000000-0000-4000-8000-000000000005','tenant@review.invalid',now());
insert into public.user_account(user_id,email,role,account_status,contact_number,full_name)
 select id,email,case right(id::text,1) when '1' then 'admin' when '3' then 'owner' when '5' then 'tenant' else 'provider' end::public.account_type,
 'active','012-345 6789','Review verification' from auth.users where email like '%@review.invalid';
insert into public.admin(admin_id,admin_code) values('69000000-0000-4000-8000-000000000001','REVIEW-CHECK');
insert into public.provider_profile(provider_id,full_name,service_area,service_origin_address,hourly_rate)
 values('69000000-0000-4000-8000-000000000002','Review Cleaning','Kuala Lumpur','PV18 Residences',40),
 ('69000000-0000-4000-8000-000000000004','Incomplete Cleaning','Kuala Lumpur','Incomplete',40);
insert into public.provider_capability(provider_id,service_type_id)
 select '69000000-0000-4000-8000-000000000002',service_type_id from public.service_type where name='Standard cleaning';
insert into app_private.provider_location(provider_id,area_ids,origin_snapshot)
 values('69000000-0000-4000-8000-000000000002',array['my-kl'],'PV18 Residences');
insert into public.provider_weekly_slot(provider_id,weekday,start_time,end_time)
 select '69000000-0000-4000-8000-000000000002',d,'08:00','18:00' from generate_series(1,7)d;
insert into app_private.cleaning_package(provider_id,service_type_id,service_kind,duration_minutes,cleaner_count,total_price,package_scope,enabled)
 select '69000000-0000-4000-8000-000000000002',service_type_id,'standard',120,1,80,'Standard room cleaning',true
 from public.service_type where name='Standard cleaning';
insert into public.property(property_id,owner_id,unit_name,building_name,address,cleaning_window_start,cleaning_window_end)
 values('69000000-0000-4000-8000-000000000010','69000000-0000-4000-8000-000000000003','B-101','Review Residence','Review address','08:00','18:00');
insert into app_private.property_location(property_id,area_id,address_snapshot)
 values('69000000-0000-4000-8000-000000000010','my-kl','Review address');
insert into public.booking(booking_id,owner_id,provider_id,property_id,service_type_id,requested_start_at,requested_end_at,current_status,
 quote_currency,quote_basis,quoted_rate,quoted_amount,quoted_duration_minutes)
 select '69000000-0000-4000-8000-000000000020','69000000-0000-4000-8000-000000000003',
 '69000000-0000-4000-8000-000000000002','69000000-0000-4000-8000-000000000010',service_type_id,
 ((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3+time '09:00') at time zone 'Asia/Kuala_Lumpur',
 ((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3+time '11:00') at time zone 'Asia/Kuala_Lumpur','Pending','MYR','hourly',40,80,120
 from public.service_type where name='Standard cleaning';
set local role authenticated;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;begin
 r:=public.my_provider_application(); assert (r->>'ready')::boolean;
 assert r->>'status'='pending';
 assert public.accept_pending_booking('69000000-0000-4000-8000-000000000020')->>'reason'='provider_not_approved';
 begin perform public.admin_provider_application_summary();raise exception 'Provider saw Admin summary';exception when insufficient_privilege then null;end;
 begin perform public.admin_provider_application('69000000-0000-4000-8000-000000000004');raise exception 'Provider read another application';exception when insufficient_privilege then null;end;
 begin perform public.review_provider_application((r->>'provider_id')::uuid,r->>'token','approve',array['business','location','services','hours']);raise exception 'Provider self approved';exception when insufficient_privilege then null;end;
 begin update public.provider_profile set approval_change_reason='Forged reason' where provider_id=auth.uid();raise exception 'Provider forged review';exception when insufficient_privilege then null;end;
 begin update public.provider_profile set approval_status='approved' where provider_id=auth.uid();raise exception 'Direct approval allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000003',true);
do $$begin
 begin perform public.admin_provider_applications();raise exception 'Owner read queue';exception when insufficient_privilege then null;end;
 begin perform public.my_provider_application();raise exception 'Owner got Provider application';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000005',true);
do $$begin
 begin perform public.admin_provider_application_summary();raise exception 'Tenant read queue';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb;token text;begin
 r:=public.admin_provider_application('69000000-0000-4000-8000-000000000002');token:=r->>'token';
 assert (r->>'ready')::boolean;
 assert (public.admin_provider_application_summary()->>'pending')::int>=2;
 assert jsonb_array_length(public.admin_provider_applications()->'items')>=2;
 begin perform public.review_provider_application((r->>'provider_id')::uuid,token,'approve',array['business']);raise exception 'Incomplete checklist approved';exception when invalid_parameter_value then null;end;
 begin perform public.review_provider_application((r->>'provider_id')::uuid,token,'request_changes','{}','');raise exception 'Empty reason allowed';exception when invalid_parameter_value then null;end;
 r:=public.review_provider_application((r->>'provider_id')::uuid,token,'request_changes','{}','Please clarify your service scope.');
 assert r->>'status'='changes_requested' and r->>'change_reason'='Please clarify your service scope.';
 begin perform public.review_provider_application((r->>'provider_id')::uuid,token,'approve',array['business','location','services','hours']);raise exception 'Stale duplicate decision allowed';exception when sqlstate 'PT409' then null;end;
 r:=public.admin_provider_application('69000000-0000-4000-8000-000000000004');
 assert not(r->>'ready')::boolean;
 begin perform public.review_provider_application((r->>'provider_id')::uuid,r->>'token','approve',array['business','location','services','hours']);raise exception 'Incomplete Provider approved';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;begin
 r:=public.my_provider_application();assert r->>'change_reason'='Please clarify your service scope.';
 r:=public.resubmit_provider_application(r->>'token');assert r->>'status'='pending';
 assert public.accept_pending_booking('69000000-0000-4000-8000-000000000020')->>'reason'='provider_not_approved';
end$$;
-- Review token must also catch package and working-hour edits.
reset role;
select set_config('review.test.token',(app_private.provider_application_data('69000000-0000-4000-8000-000000000002')->>'token'),true);
update app_private.cleaning_package set total_price=90 where provider_id='69000000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb;begin
 begin perform public.review_provider_application('69000000-0000-4000-8000-000000000002',current_setting('review.test.token'),'approve',array['business','location','services','hours']);raise exception 'Stale package approved';exception when sqlstate 'PT409' then null;end;
end$$;
reset role;
select set_config('review.test.token',(app_private.provider_application_data('69000000-0000-4000-8000-000000000002')->>'token'),true);
update public.provider_weekly_slot set end_time='17:00' where provider_id='69000000-0000-4000-8000-000000000002' and weekday=1;
set local role authenticated;
do $$begin
 begin perform public.review_provider_application('69000000-0000-4000-8000-000000000002',current_setting('review.test.token'),'approve',array['business','location','services','hours']);raise exception 'Stale hours approved';exception when sqlstate 'PT409' then null;end;
end$$;
reset role;
update auth.users set email_confirmed_at=null where id='69000000-0000-4000-8000-000000000002';
set local role authenticated;
do $$declare r jsonb;begin
 r:=public.admin_provider_application('69000000-0000-4000-8000-000000000002');
 assert not(r->>'ready')::boolean and not(r->'checks'->>'email')::boolean;
 begin perform public.review_provider_application((r->>'provider_id')::uuid,r->>'token','approve',array['business','location','services','hours']);raise exception 'Unconfirmed email approved';exception when invalid_parameter_value then null;end;
end$$;
reset role;
update auth.users set email_confirmed_at=now() where id='69000000-0000-4000-8000-000000000002';
update public.admin set is_active=false where admin_id='69000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$begin
 begin perform public.admin_provider_application_summary();raise exception 'Inactive Admin accessed review';exception when insufficient_privilege then null;end;
end$$;
reset role;
update public.admin set is_active=true where admin_id='69000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$declare r jsonb;begin
 r:=public.admin_provider_application('69000000-0000-4000-8000-000000000002');
 r:=public.review_provider_application((r->>'provider_id')::uuid,r->>'token','approve',array['business','location','services','hours']);
 assert r->>'status'='approved' and r->'change_reason'='null'::jsonb;
end$$;
select set_config('request.jwt.claim.sub','69000000-0000-4000-8000-000000000002',true);
do $$declare result jsonb;begin
 assert public.my_provider_application()->>'status'='approved';
 result:=public.accept_pending_booking('69000000-0000-4000-8000-000000000020');
 assert (result->>'accepted')::boolean,result::text;
end$$;
reset role;
do $$begin
 assert (select count(*) from app_private.provider_application_event where provider_id='69000000-0000-4000-8000-000000000002')=3;
 assert not has_function_privilege('anon','public.my_provider_application()','execute');
 assert not has_function_privilege('authenticated','app_private.provider_application_data(uuid)','execute');
 assert not has_table_privilege('authenticated','app_private.provider_application_event','select');
end$$;
rollback;
