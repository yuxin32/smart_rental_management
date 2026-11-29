-- Rollback-only synthetic tests. Disposable PostgreSQL; no funds, gateway or email.
begin;
insert into auth.users(id,email) values
 ('62000000-0000-4000-8000-000000000001','owner@demo-payments.invalid'),
 ('62000000-0000-4000-8000-000000000002','provider@demo-payments.invalid'),
 ('62000000-0000-4000-8000-000000000003','foreign@demo-payments.invalid');
insert into public.user_account(user_id,email,role)
 select id,email,case when id='62000000-0000-4000-8000-000000000002' then 'provider' else 'owner' end::public.account_type
 from auth.users where email like '%@demo-payments.invalid';
insert into public.provider_profile(provider_id,service_area,service_origin_address,hourly_rate,approval_status)
 values('62000000-0000-4000-8000-000000000002','Synthetic area','Synthetic origin',62.75,'approved');
insert into public.property(property_id,owner_id,unit_name,building_name,address)
 values('62000000-0000-4000-8000-000000000010','62000000-0000-4000-8000-000000000001','A-01-01','Synthetic building','Synthetic address');
insert into public.service_type(service_type_id,name) values('62000000-0000-4000-8000-000000000011','Payment fixture cleaning');
insert into public.booking(booking_id,owner_id,provider_id,property_id,service_type_id,requested_start_at,requested_end_at,
 current_status,quote_basis,quoted_rate,quoted_duration_minutes,quoted_amount)
 select ('62000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,
 '62000000-0000-4000-8000-000000000001','62000000-0000-4000-8000-000000000002',
 '62000000-0000-4000-8000-000000000010','62000000-0000-4000-8000-000000000011',
 now()-interval '2 days',now()-interval '2 days'+interval '2 hours',
 case when n=21 then 'Pending' else 'Completed' end::public.booking_status_enum,
 case when n<>22 then 'hourly' end,case when n<>22 then 62.75 end,
 case when n<>22 then 120 end,case when n<>22 then 125.50 end from generate_series(20,23)n;
insert into public.booking_status_history(booking_id,changed_by_user_id,new_status,changed_at)
 select booking_id,provider_id,'Completed',now()-interval '1 day' from public.booking
 where booking_id in ('62000000-0000-4000-8000-000000000020','62000000-0000-4000-8000-000000000022','62000000-0000-4000-8000-000000000023');
-- End fixtures. Harness reuses only the preceding synthetic setup for concurrency.

do $$begin
 assert not has_table_privilege('authenticated','app_private.cleaning_demo_payment_attempt','INSERT');
 assert not has_table_privilege('authenticated','app_private.cleaning_demo_payment_attempt','SELECT');
 assert not has_table_privilege('service_role','app_private.cleaning_demo_payment_attempt','UPDATE');
 assert not has_function_privilege('anon','public.begin_cleaning_demo_payment(uuid,text,uuid)','EXECUTE');
 assert not has_function_privilege('service_role','public.finish_cleaning_demo_payment(uuid,text)','EXECUTE');
end$$;
select set_config('test.demo.original',(select jsonb_agg(to_jsonb(b) order by booking_id)::text from public.booking b),true);
select set_config('test.demo.tenant',(select count(*)::text from public.payment_transaction),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','62000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb;begin
 r:=public.cleaning_demo_payment_status('62000000-0000-4000-8000-000000000020');
 assert r->>'status'='unpaid' and (r->>'amount_minor')::integer=12550 and r->>'mode'='demo';
 assert r->>'simulation'='true' and r->>'attempt_id' is null;
 perform set_config('test.demo.owner_gross',public.owner_spending('allTime')->>'gross',true);
 begin perform public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000021','card','62000000-0000-4000-8000-000000000030');
  raise exception 'Accepted payment before completion';exception when invalid_parameter_value then null;end;
 begin perform public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000022','card','62000000-0000-4000-8000-000000000030');
  raise exception 'Accepted missing quote';exception when invalid_parameter_value then null;end;
 begin perform public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','unknown','62000000-0000-4000-8000-000000000030');
  raise exception 'Accepted unsupported method';exception when invalid_parameter_value then null;end;
 r:=public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','card','62000000-0000-4000-8000-000000000030');
 perform set_config('test.demo.attempt',r->>'attempt_id',true);
 assert r->>'status'='pending' and r->>'payment_method'='card';
 assert public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','card','62000000-0000-4000-8000-000000000030')->>'attempt_id'=r->>'attempt_id';
 assert public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','fpx','62000000-0000-4000-8000-000000000031')->>'attempt_id'=r->>'attempt_id';
 begin perform public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000023','card','62000000-0000-4000-8000-000000000030');
  raise exception 'Token moved to another booking';exception when sqlstate 'PT409' then null;end;
 begin perform public.finish_cleaning_demo_payment((r->>'attempt_id')::uuid,'pending');
  raise exception 'Invalid terminal outcome accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','62000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;begin
 r:=public.cleaning_demo_payment_status('62000000-0000-4000-8000-000000000020');
 assert r->>'status'='pending' and (r->>'amount_minor')::integer=12550;
 perform set_config('test.demo.provider_gross',public.provider_earnings('allTime')->>'gross',true);
 begin perform public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','card','62000000-0000-4000-8000-000000000032');
  raise exception 'Provider initiated payment';exception when insufficient_privilege then null;end;
 begin perform public.finish_cleaning_demo_payment(current_setting('test.demo.attempt')::uuid,'paid');
  raise exception 'Provider marked payment paid';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','62000000-0000-4000-8000-000000000003',true);
do $$begin
 begin perform public.cleaning_demo_payment_status('62000000-0000-4000-8000-000000000020');
  raise exception 'Foreign owner read payment';exception when insufficient_privilege then null;end;
 begin perform public.finish_cleaning_demo_payment(current_setting('test.demo.attempt')::uuid,'paid');
  raise exception 'Foreign owner changed payment';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','62000000-0000-4000-8000-000000000001',true);
do $$declare r jsonb;first_id uuid:=current_setting('test.demo.attempt')::uuid;stamp text;begin
 r:=public.finish_cleaning_demo_payment(first_id,'failed');assert r->>'status'='failed';
 assert public.finish_cleaning_demo_payment(first_id,'paid')->>'status'='failed';
 assert public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','card','62000000-0000-4000-8000-000000000030')->>'status'='failed';
 r:=public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','fpx','62000000-0000-4000-8000-000000000033');
 assert (r->>'attempt_id')::uuid<>first_id;
 r:=public.finish_cleaning_demo_payment((r->>'attempt_id')::uuid,'cancelled');assert r->>'status'='cancelled';
 r:=public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','ewallet','62000000-0000-4000-8000-000000000034');
 r:=public.finish_cleaning_demo_payment((r->>'attempt_id')::uuid,'paid');
 assert r->>'status'='paid' and r->>'paid_at' is not null and r->>'reference'='DEMO-'||(r->>'attempt_id');
 stamp:=r->>'paid_at';
 assert public.finish_cleaning_demo_payment((r->>'attempt_id')::uuid,'cancelled')->>'status'='paid';
 assert public.begin_cleaning_demo_payment('62000000-0000-4000-8000-000000000020','card','62000000-0000-4000-8000-000000000035')->>'paid_at'=stamp;
 assert public.owner_spending('allTime')->>'gross'=current_setting('test.demo.owner_gross');
end$$;
select set_config('request.jwt.claim.sub','62000000-0000-4000-8000-000000000002',true);
do $$begin
 assert public.cleaning_demo_payment_status('62000000-0000-4000-8000-000000000020')->>'status'='paid';
 assert public.provider_earnings('allTime')->>'gross'=current_setting('test.demo.provider_gross');
end$$;
reset role;
do $$begin
 assert (select count(*) from app_private.cleaning_demo_payment_attempt)=3;
 assert (select jsonb_agg(to_jsonb(b) order by booking_id) from public.booking b)=current_setting('test.demo.original')::jsonb;
 assert (select count(*) from public.payment_transaction)=current_setting('test.demo.tenant')::integer;
end$$;
-- A copied function must not permit simulation after an environment switch.
update public.app_deployment_environment set environment='production' where singleton;
set local role authenticated;
do $$begin
 begin perform public.cleaning_demo_payment_status('62000000-0000-4000-8000-000000000020');
  raise exception 'Production allowed demo payment';exception when insufficient_privilege then null;end;
end$$;
reset role;
rollback;
