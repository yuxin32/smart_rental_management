-- Synthetic, rollback-only verification. No real photos, accounts or bookings.
begin;
insert into auth.users(id,email) values
 ('65000000-0000-4000-8000-000000000001','owner@editor.invalid'),
 ('65000000-0000-4000-8000-000000000002','provider@editor.invalid'),
 ('65000000-0000-4000-8000-000000000003','other@editor.invalid');
insert into public.user_account(user_id,email,role)
 select id,email,case when id='65000000-0000-4000-8000-000000000001' then 'owner' else 'provider' end::public.account_type
 from auth.users where email like '%@editor.invalid';
insert into public.provider_profile(provider_id,service_area,service_origin_address,hourly_rate,approval_status)
 values('65000000-0000-4000-8000-000000000002','Kuala Lumpur','Original origin',40,'approved'),
 ('65000000-0000-4000-8000-000000000003','Kuala Lumpur','Other origin',40,'pending');
insert into public.service_type(service_type_id,name) values('65000000-0000-4000-8000-000000000011','Editor cleaning');
insert into public.provider_capability(provider_id,service_type_id)
 values('65000000-0000-4000-8000-000000000002','65000000-0000-4000-8000-000000000011');
insert into public.provider_weekly_slot(provider_id,weekday,start_time,end_time)
 select '65000000-0000-4000-8000-000000000002',d,'08:00','18:00' from generate_series(1,7)d;
insert into public.property(property_id,owner_id,unit_name,building_name,address)
 values('65000000-0000-4000-8000-000000000010','65000000-0000-4000-8000-000000000001','A-1','Building','Address');
insert into public.booking(booking_id,owner_id,provider_id,property_id,service_type_id,requested_start_at,requested_end_at,current_status)
 select '65000000-0000-4000-8000-000000000020','65000000-0000-4000-8000-000000000001',
 '65000000-0000-4000-8000-000000000002','65000000-0000-4000-8000-000000000010',
 '65000000-0000-4000-8000-000000000011',
 ((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3+time '09:00') at time zone 'Asia/Kuala_Lumpur',
 ((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3+time '11:00') at time zone 'Asia/Kuala_Lumpur','Accepted';
set local role authenticated;
select set_config('request.jwt.claim.sub','65000000-0000-4000-8000-000000000002',true);
insert into storage.objects(bucket_id,name,metadata) values('provider-avatars',
 '65000000-0000-4000-8000-000000000002/65000000-0000-4000-8000-000000000099.jpg',
 '{"mimetype":"image/jpeg","size":200}');

do $$declare b jsonb;r jsonb;input jsonb;offday text;jobday integer;photo text;
begin
 b:=public.my_provider_profile_editor();
 assert b->'weekly_state'->>'provider_id'='65000000-0000-4000-8000-000000000002';
 photo:='65000000-0000-4000-8000-000000000002/65000000-0000-4000-8000-000000000099.jpg';
 input:=jsonb_build_object('full_name','Saved provider','bio','Saved biography','contact_number',null,
  'service_area','Kuala Lumpur','service_origin_address','PV18 Residences, Setapak',
  'hourly_rate',40,'daily_rate',null,'avatar_color_index',2,'show_phone_to_owners',false,
  'service_type_ids',jsonb_build_array('65000000-0000-4000-8000-000000000011'));
 offday:=((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+4)::text;
 r:=public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',
  array['my-kl'],'https://www.google.com/maps?q=3.185000,101.710000','[]',b->'weekly_state'->>'revision',
  jsonb_build_array(offday),b->'unavailable_dates',photo);
 assert r->>'full_name'='Saved provider' and r->>'avatar_path'=photo;
 assert r->'unavailable_dates'=jsonb_build_array(offday) and (r->>'revision')::bigint>(b->>'revision')::bigint;
 assert jsonb_array_length(r->'confirmed_dates')=1;
 b:=r;
 input:=input||'{"full_name":"Must not persist"}'::jsonb;
 jobday:=extract(isodow from (clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3)::integer;
 begin
  perform public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
   jsonb_build_array(jsonb_build_object('weekday',jobday,'slots','[]'::jsonb)),b->'weekly_state'->>'revision',
   b->'unavailable_dates',b->'unavailable_dates',photo);
  raise exception 'Confirmed hours were removed';
 exception when check_violation then null;end;
 assert public.my_provider_profile_editor()->>'full_name'='Saved provider','Profile partially saved despite hours rejection';
 begin
  perform public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
   '[]',b->'weekly_state'->>'revision',
   (b->'unavailable_dates')||jsonb_build_array(((clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+3)::text),
   b->'unavailable_dates',photo);
  raise exception 'Confirmed date was blocked';
 exception when check_violation then null;end;
 assert public.my_provider_profile_editor()->>'full_name'='Saved provider','Profile partially saved despite date rejection';
 begin
  perform public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
   '[]','00000000000000000000000000000000',b->'unavailable_dates',b->'unavailable_dates',photo);
  raise exception 'Stale hours revision accepted';
 exception when sqlstate 'PT409' then null;end;
 begin
  perform public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
   '[]',b->'weekly_state'->>'revision',b->'unavailable_dates','[]',photo);
  raise exception 'Stale dates accepted';
 exception when sqlstate 'PT409' then null;end;
 begin
  perform public.save_provider_profile_editor(input,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
   '[]',b->'weekly_state'->>'revision',b->'unavailable_dates',b->'unavailable_dates',
   '65000000-0000-4000-8000-000000000003/65000000-0000-4000-8000-000000000099.jpg');
  raise exception 'Foreign photo accepted';
 exception when insufficient_privilege then null;end;
 delete from storage.objects where bucket_id='provider-avatars' and name=photo;
 assert exists(select 1 from storage.objects where bucket_id='provider-avatars' and name=photo),'Referenced photo deleted';
end$$;

select set_config('request.jwt.claim.sub','65000000-0000-4000-8000-000000000001',true);
do $$begin
 assert (public.provider_avatar_metadata('65000000-0000-4000-8000-000000000002')->>'avatar_path') is not null;
 assert public.provider_avatar_metadata('65000000-0000-4000-8000-000000000003') is null,'Unapproved profile exposed';
 assert (select count(*) from storage.objects where bucket_id='provider-avatars')=1;
 begin perform public.my_provider_profile_editor();raise exception 'Owner edited provider';
 exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','65000000-0000-4000-8000-000000000003',true);
do $$begin
 assert (select count(*) from storage.objects where bucket_id='provider-avatars')=0,'Another provider read private photo';
 begin insert into storage.objects(bucket_id,name) values('provider-avatars',
  '65000000-0000-4000-8000-000000000002/65000000-0000-4000-8000-000000000098.jpg');
  raise exception 'Foreign upload permitted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','65000000-0000-4000-8000-000000000002',true);
do $$declare b jsonb;i jsonb;begin
 b:=public.my_provider_profile_editor();
 i:=jsonb_build_object('full_name',b->'full_name','bio',b->'bio','contact_number',b->'contact_number',
  'service_area',b->'service_area','service_origin_address',b->'service_origin_address',
  'hourly_rate',b->'hourly_rate','daily_rate',b->'daily_rate','avatar_color_index',b->'avatar_color_index',
  'show_phone_to_owners',b->'show_phone_to_owners','service_type_ids',jsonb_build_array('65000000-0000-4000-8000-000000000011'));
 perform public.save_provider_profile_editor(i,(b->>'revision')::bigint,b->>'contact_number',array['my-kl'],null,
  '[]',b->'weekly_state'->>'revision',b->'unavailable_dates',b->'unavailable_dates',null);
 delete from storage.objects where bucket_id='provider-avatars';
 assert not exists(select 1 from storage.objects where bucket_id='provider-avatars'),'Unused image could not be removed';
 assert public.my_provider_profile_editor()->>'avatar_path' is null;
end$$;
rollback;
