-- UAT seed for Integration Staging (myetpfavvwuevdcybdes), 30 Nov 2026.
-- Requested by the project owner so Owner/Provider screens have aligned test data.
-- Everything goes through the app's own RPCs (as the acting user) so prices, hours,
-- coverage and conflicts are validated exactly as in the app. Seeded records are
-- marked "[UAT seed]" (property address, booking instructions) for cleanup.
-- Never fabricates Completed jobs, photos, payments or reviews.
-- Set dry_run := true to validate everything and roll back.
do $seed$
declare
  dry_run constant boolean := false;
  -- accounts
  tan  constant uuid := '2fe00ae2-7e66-414b-a8e7-4e817114b49d'; -- Gmail Owner A
  wan  constant uuid := 'ac853f14-abda-4ad8-9a81-e16827ca2468'; -- Gmail Owner B
  gp   constant uuid := '0b25497c-71ba-4e8e-b4db-7337fac6b736'; -- Gmail Provider
  exo  constant uuid := 'dc394369-a532-4fcb-a554-cc0d89d957f1'; -- owner@example.com
  exp_ constant uuid := 'bef9994a-e2cc-4d65-8581-677875040f07'; -- provider@example.com
  adm  constant uuid := '4893f72b-d862-43a9-906d-ca56d3fee2f7'; -- shared Admin account
  std  constant uuid := '73be2d3c-ef43-48f9-bcb9-18da2184121c'; -- Standard cleaning
  deep constant uuid := 'cbe2194d-0a37-44b4-a55d-8f1ebabd6374'; -- Deep cleaning
  -- existing properties
  gtower  constant uuid := '74d815dc-036f-44f0-9d37-61c0a8ac549d'; -- tan: Gtower A19-08 (Setapak)
  maple_a constant uuid := 'a257147d-5423-5481-b32d-f14e1edd1c76'; -- exo: Maple Residence A-101 (Setapak)
  seri_a  constant uuid := '3f97fa6a-cc3c-489d-b726-591ee414f3d4'; -- exo: Seri Residence A-101
  seri_b  constant uuid := '4f3d4d4b-b16b-471a-a445-6cafadff9bb9'; -- exo: Seri Residence A-102
  maple_b constant uuid := '1e2b2fa4-e005-52a3-8325-b297f1b567d5'; -- exo: Maple Residence B-201
  p jsonb; r jsonb; tok text;
  props jsonb := '{}'; booking_ids uuid[] := '{}';
  n_props int := 0; n_pending int := 0; n_accepted int := 0; n_declined int := 0;
  rec record;
begin
  if not exists(select 1 from public.app_deployment_environment where singleton
     and environment='staging' and project_ref='myetpfavvwuevdcybdes') then
    raise exception 'Integration Staging required'; end if;
  if exists(select 1 from public.booking where instructions like '[UAT seed]%') then
    raise exception 'UAT seed already present; run cleanup first'; end if;

  -- 1. Gmail Provider: hours 07:00-21:00 Mon-Sat, Standard+Deep, packages, Setapak+Kepong coverage.
  update app_private.provider_location set area_ids=array['my-kl-kepong','my-kl-setapak'] where provider_id=gp;
  if not found then raise exception 'Gmail Provider location missing'; end if;
  delete from public.provider_weekly_slot where provider_id=gp;
  insert into public.provider_weekly_slot(provider_id,weekday,start_time,end_time)
    select gp,d,time '07:00',time '21:00' from generate_series(1,6) d;
  insert into public.provider_capability(provider_id,service_type_id) values(gp,deep) on conflict do nothing;
  perform set_config('request.jwt.claim.sub',gp::text,true);
  perform set_config('request.jwt.claims',json_build_object('sub',gp,'role','authenticated')::text,true);
  for rec in select * from (values
     (std,120,1,90.00,'Routine floor, bathroom and kitchen surface cleaning.'),
     (std,180,1,130.00,'Routine cleaning plus bedrooms, wardrobes (outside) and balcony.'),
     (std,240,1,170.00,'Full routine cleaning for larger units, including windows (inside).'),
     (deep,240,2,320.00,'Two-person deep clean: kitchen degrease, bathroom descale, floors.'),
     (deep,360,2,450.00,'Two-person deep clean for move-in/move-out, including cabinets inside.'))
     v(svc,mins,crew,price,scope) loop
    perform public.save_my_cleaning_package(rec.svc,rec.mins,rec.crew,rec.price,rec.scope,true,0,null);
  end loop;

  -- 2. Admin approves the Gmail Provider through the review RPC (all four checks).
  perform set_config('request.jwt.claim.sub',adm::text,true);
  perform set_config('request.jwt.claims',json_build_object('sub',adm,'role','authenticated')::text,true);
  r := public.admin_provider_application(gp);
  if not coalesce((r->>'ready')::boolean,false) then
    raise exception 'Gmail Provider application not ready: %', r->'checks'; end if;
  r := public.review_provider_application(gp,r->>'token','approve',array['business','location','services','hours'],null);
  if r->>'status'<>'approved' then raise exception 'Approval failed: %', r->>'status'; end if;

  -- 3. Owner rental units (3 each Gmail Owner) via create_located_property.
  for rec in select * from (values
     ('tan_ria',  tan,'B-12-03','Residensi Setapak Ria','Jalan Genting Kelang, Setapak (UAT test address)',3,1100,'my-kl-setapak'),
     ('tan_danau',tan,'D-15-02','Danau Kota Suites','Jalan Danau Kota, Setapak (UAT test address)',2,900,'my-kl-setapak'),
     ('tan_vista',tan,'A-08-11','Vista Kepong','Jalan Kepong Baru, Kepong (UAT test address)',2,850,'my-kl-kepong'),
     ('wan_kepong',wan,'A-10-06','Kepong Sentral Residensi','Jalan Kepong, Kepong (UAT test address)',3,1050,'my-kl-kepong'),
     ('wan_mutiara',wan,'B-05-09','Mutiara Residence','Jalan Usahawan, Setapak (UAT test address)',1,600,'my-kl-setapak'),
     ('wan_prima',wan,'C-18-01','Prima Setapak','Jalan Prima Setapak, Setapak (UAT test address)',2,880,'my-kl-setapak'))
     v(k,owner,unit,bld,addr,beds,sqft,area) loop
    perform set_config('request.jwt.claim.sub',rec.owner::text,true);
    perform set_config('request.jwt.claims',json_build_object('sub',rec.owner,'role','authenticated')::text,true);
    r := public.create_located_property(jsonb_build_object('unit_name',rec.unit,'building_name',rec.bld,
      'address',rec.addr||' [UAT seed]','bedrooms',rec.beds,'size_sqft',rec.sqft),rec.area,null);
    props := props || jsonb_build_object(rec.k, r->>'property_id');
    n_props := n_props + 1;
  end loop;
  props := props || jsonb_build_object('gtower',gtower,'maple_a',maple_a,'seri_a',seri_a,'seri_b',seri_b,'maple_b',maple_b);

  -- Existing owner@example.com units without a saved area get Setapak so they can be booked.
  insert into app_private.property_location(property_id,area_id,address_snapshot)
    select x.id, 'my-kl-setapak', pr.address from (values (seri_a),(seri_b),(maple_b)) x(id)
    join public.property pr on pr.property_id=x.id
    on conflict (property_id) do nothing;

  -- 4. Bookings through create_pending_package_booking (Owner), then accept/decline (Provider).
  for rec in select * from (values
    -- key, owner, provider, property, service, minutes, crew, MYT start, outcome, note
    ('T1',tan,gp,'gtower',   std,180,1,'2026-12-02 07:00','accept', 'Early start before 08:00 (071 check).'),
    ('T2',tan,gp,'tan_ria',  deep,240,2,'2026-12-03 09:00','accept','Deep clean before new tenant.'),
    ('T3',tan,gp,'tan_danau',std,120,1,'2026-12-04 19:00','pending','Evening slot after 18:00 (071 check).'),
    ('T4',tan,gp,'tan_vista',std,240,1,'2026-12-08 13:00','pending','Please bring vacuum for carpet.'),
    ('T5',tan,gp,'gtower',   std,120,1,'2026-12-05 10:00','decline','Owner wants Saturday morning.'),
    ('T6',tan,gp,'tan_ria',  std,180,1,'2026-12-10 15:00','pending','Routine clean.'),
    ('W1',wan,gp,'wan_kepong',deep,360,2,'2026-12-02 12:00','accept','Move-out deep clean.'),
    ('W2',wan,gp,'wan_mutiara',std,120,1,'2026-12-04 08:00','accept','Studio unit, key at guardhouse.'),
    ('W3',wan,gp,'wan_prima', std,180,1,'2026-12-07 18:00','pending','Evening slot after 18:00 (071 check).'),
    ('W4',wan,gp,'wan_kepong',std,120,1,'2026-12-09 10:00','pending','Routine clean.'),
    ('W5',wan,gp,'wan_mutiara',std,240,1,'2026-12-03 14:00','decline','Full unit clean.'),
    ('W6',wan,gp,'wan_prima', deep,240,2,'2026-12-11 08:00','pending','Kitchen degrease needed.'),
    ('X1',tan,exp_,'gtower',  std,120,1,'2026-12-09 09:00','pending','Trying a different provider.'),
    ('X2',wan,exp_,'wan_mutiara',std,180,1,'2026-12-10 13:00','accept','Trying a different provider.'),
    ('E1',exo,exp_,'maple_a', std,120,1,'2026-12-02 10:00','accept', 'Routine clean.'),
    ('E2',exo,exp_,'seri_a',  std,180,1,'2026-12-03 09:00','accept', 'Routine clean.'),
    ('E3',exo,exp_,'seri_b',  std,240,1,'2026-12-04 13:00','accept', 'Larger unit.'),
    ('E4',exo,exp_,'maple_b', std,120,1,'2026-12-05 08:00','pending','Routine clean.'),
    ('E5',exo,exp_,'maple_a', std,180,1,'2026-12-06 14:00','pending','Sunday afternoon.'),
    ('E6',exo,exp_,'seri_a',  std,120,1,'2026-12-08 10:00','pending','Routine clean.'),
    ('E7',exo,exp_,'seri_b',  std,240,1,'2026-12-11 08:00','accept', 'Before tenant move-in.'),
    ('E8',exo,exp_,'maple_b', std,180,1,'2026-12-12 13:00','pending','Routine clean.'),
    ('E9',exo,exp_,'maple_a', std,120,1,'2026-12-05 15:00','decline','Saturday afternoon.'),
    ('E10',exo,exp_,'seri_a', std,120,1,'2026-12-13 10:00','decline','Sunday morning.'))
    v(k,owner,prov,prop,svc,mins,crew,start_myt,outcome,note) loop
    declare
      s timestamptz := (rec.start_myt::timestamp) at time zone 'Asia/Kuala_Lumpur';
      e timestamptz := ((rec.start_myt::timestamp) + make_interval(mins => rec.mins)) at time zone 'Asia/Kuala_Lumpur';
      pk app_private.cleaning_package%rowtype; bid uuid;
    begin
      select * into pk from app_private.cleaning_package where provider_id=rec.prov and service_type_id=rec.svc
        and duration_minutes=rec.mins and cleaner_count=rec.crew and enabled;
      if not found then raise exception '% : package missing', rec.k; end if;
      perform set_config('request.jwt.claim.sub',rec.owner::text,true);
      perform set_config('request.jwt.claims',json_build_object('sub',rec.owner,'role','authenticated')::text,true);
      r := public.create_pending_package_booking(gen_random_uuid(),rec.prov,(props->>rec.prop)::uuid,rec.svc,s,e,
            pk.package_id,pk.total_price,pk.revision,'[UAT seed] '||rec.note);
      if r->>'created' is distinct from 'true' then raise exception '% : create failed %', rec.k, r; end if;
      bid := (r->>'booking_id')::uuid; booking_ids := booking_ids || bid;
      perform set_config('request.jwt.claim.sub',rec.prov::text,true);
      perform set_config('request.jwt.claims',json_build_object('sub',rec.prov,'role','authenticated')::text,true);
      if rec.outcome='accept' then
        r := public.accept_pending_booking(bid);
        if r->>'accepted' is distinct from 'true' then raise exception '% : accept failed %', rec.k, r; end if;
        n_accepted := n_accepted + 1;
      elsif rec.outcome='decline' then
        r := public.decline_pending_booking(bid,'Already committed to another job at this time. Please choose another slot.');
        n_declined := n_declined + 1;
      else
        n_pending := n_pending + 1;
      end if;
    end;
  end loop;

  r := jsonb_build_object('properties_created',n_props,'bookings',cardinality(booking_ids),
        'pending',n_pending,'accepted',n_accepted,'declined',n_declined,
        'gmail_provider',(select approval_status from public.provider_profile where provider_id=gp));
  if dry_run then raise exception 'DRY RUN OK (rolled back): %', r; end if;
  raise notice 'UAT seed done: %', r;
end
$seed$;
