-- Rollback-only synthetic regressions for migration 071 (no rental-unit cleaning window).
-- Run after migrations 001-071 as postgres on a disposable database. Never run remotely.
begin;
insert into auth.users(id,email) values
 ('71000000-0000-4000-8000-000000000001','owner@window.invalid'),
 ('71000000-0000-4000-8000-000000000002','provider@window.invalid');
insert into public.user_account(user_id,email,role) values
 ('71000000-0000-4000-8000-000000000001','owner@window.invalid','owner'),
 ('71000000-0000-4000-8000-000000000002','provider@window.invalid','provider');
insert into public.provider_profile(provider_id,service_area,service_origin_address,hourly_rate,approval_status,full_name)
 values('71000000-0000-4000-8000-000000000002','Test coverage','PRIVATE START',40,'approved','Synthetic Provider');
insert into public.service_type(service_type_id,name) values('71000000-0000-4000-8000-000000000010','Window removal cleaning');
insert into public.provider_capability(provider_id,service_type_id)
 values('71000000-0000-4000-8000-000000000002','71000000-0000-4000-8000-000000000010');
-- Provider works 06:00-22:00 every day; the unit keeps the legacy 08:00-18:00 column defaults.
insert into public.provider_weekly_slot(provider_id,weekday,start_time,end_time)
 select '71000000-0000-4000-8000-000000000002',n,'06:00','22:00' from generate_series(1,7)n;
insert into public.property(property_id,owner_id,unit_name,building_name,address)
 values('71000000-0000-4000-8000-000000000020','71000000-0000-4000-8000-000000000001','A-24-08','SYNTHETIC','SYNTHETIC ADDRESS');
insert into app_private.property_location(property_id,area_id,address_snapshot)
 values('71000000-0000-4000-8000-000000000020','my-kl-setapak','SYNTHETIC ADDRESS');
insert into app_private.provider_location(provider_id,area_ids,origin_snapshot)
 values('71000000-0000-4000-8000-000000000002',array['my-kl'],'PRIVATE START');
select set_config('test.win.day',(((now() at time zone 'Asia/Kuala_Lumpur')::date+7))::text,true);

do $$begin
 assert not exists(select 1 from pg_trigger where tgname='lock_property_window_before'),'Window lock trigger must be dropped';
 assert to_regprocedure('public.lock_property_window_change()') is null,'Window lock function must be dropped';
 assert not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname in('public','app_private') and strpos(p.prosrc,'cleaning_window')>0
  and p.oid<>'public.save_my_property(uuid,bigint,jsonb)'::regprocedure),'No function may enforce the window';
 assert (select cleaning_window_start from public.property where property_id='71000000-0000-4000-8000-000000000020')='08:00',
  'Legacy column is retained, not rewritten';
end$$;

set local role authenticated;
select set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);
do $$declare d date:=current_setting('test.win.day')::date;
 t timestamptz:=(d+time '06:30') at time zone 'Asia/Kuala_Lumpur'; r jsonb;x jsonb;rev bigint;
begin
 -- Matching and request creation before the old 08:00 window start.
 r:=public.find_provider_matches('71000000-0000-4000-8000-000000000020','71000000-0000-4000-8000-000000000010',t,t+interval '2 hours');
 assert jsonb_array_length(r->'current')=1,'06:30 must match a Provider working from 06:00: '||r::text;
 x:=public.create_pending_booking('71000000-0000-4000-8000-000000000030','71000000-0000-4000-8000-000000000002',
  '71000000-0000-4000-8000-000000000020','71000000-0000-4000-8000-000000000010',t,t+interval '2 hours',80,'hourly','');
 assert x->>'created'='true','06:30 request must be created: '||x::text;
 perform set_config('test.win.booking',x->>'booking_id',true);
 -- Provider working hours still apply.
 x:=public.create_pending_booking('71000000-0000-4000-8000-000000000031','71000000-0000-4000-8000-000000000002',
  '71000000-0000-4000-8000-000000000020','71000000-0000-4000-8000-000000000010',
  (d+time '21:00') at time zone 'Asia/Kuala_Lumpur',(d+time '23:00') at time zone 'Asia/Kuala_Lumpur',80,'hourly','');
 assert x->>'reason'='availability','After Provider hours must be rejected: '||x::text;
 -- A request must still start and finish on the same Malaysia date.
 x:=public.create_pending_booking('71000000-0000-4000-8000-000000000032','71000000-0000-4000-8000-000000000002',
  '71000000-0000-4000-8000-000000000020','71000000-0000-4000-8000-000000000010',
  (d+time '23:00') at time zone 'Asia/Kuala_Lumpur',(d+1+time '01:00') at time zone 'Asia/Kuala_Lumpur',80,'hourly','');
 assert x->>'reason'='same_day_required','Cross-midnight request must be rejected: '||x::text;
 -- Reschedule the pending request to 19:00, after the old 18:00 window end.
 x:=public.revise_pending_booking(current_setting('test.win.booking')::uuid,
  (d+time '19:00') at time zone 'Asia/Kuala_Lumpur',(d+time '21:00') at time zone 'Asia/Kuala_Lumpur','');
 assert x->>'revised'='true','19:00 revision must be accepted: '||x::text;
 -- Rental unit editor: new clients omit the window; older clients may still send it.
 select property_revision into rev from public.property where property_id='71000000-0000-4000-8000-000000000020';
 x:=public.save_my_property('71000000-0000-4000-8000-000000000020',rev,
  '{"unit_name":"A-24-08","building_name":"SYNTHETIC","address":"SYNTHETIC ADDRESS","bedrooms":2,"size_sqft":800}');
 select property_revision into rev from public.property where property_id='71000000-0000-4000-8000-000000000020';
 x:=public.save_my_property('71000000-0000-4000-8000-000000000020',rev,
  '{"unit_name":"A-24-08","building_name":"SYNTHETIC","address":"SYNTHETIC ADDRESS","bedrooms":2,"size_sqft":800,
    "cleaning_window_start":"12:00","cleaning_window_end":"11:00"}');
 assert (select cleaning_window_start from public.property where property_id='71000000-0000-4000-8000-000000000020')='08:00',
  'Legacy window values from older clients are ignored';
 begin
  perform public.save_my_property('71000000-0000-4000-8000-000000000020',rev+1,
   '{"unit_name":"A-24-08","building_name":"SYNTHETIC","address":"SYNTHETIC ADDRESS","bedrooms":2,"size_sqft":800,"surprise":1}');
  raise exception 'Unknown property keys must still be rejected';
 exception when invalid_parameter_value then null;end;
end$$;

-- Provider acceptance rechecks real availability, not the removed window.
select set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000002',true);
do $$declare r jsonb;begin
 r:=public.accept_pending_booking(current_setting('test.win.booking')::uuid);
 assert r->>'accepted'='true','19:00 acceptance must succeed: '||r::text;
end$$;
rollback;
