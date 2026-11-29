-- 071 Remove the rental-unit "Permissible cleaning window".
-- The Owner now chooses date, start time and package length in Request cleaning.
-- Unchanged: Provider approval, service type, service area, weekly working hours,
-- unavailable dates, booking conflicts, package duration, quote and response
-- deadline checks, plus the rule that a request starts and finishes on the same
-- Malaysia date. Function bodies below are the 001-070 definitions with only the
-- window condition removed. The columns stay (unused) so no data is lost and older
-- app builds that still send them keep working.

-- Request creation
CREATE OR REPLACE FUNCTION app_private.create_pending_booking_core(p_client_request_id uuid, p_provider_id uuid, p_property_id uuid, p_service_type_id uuid, p_start_at timestamp with time zone, p_end_at timestamp with time zone, p_expected_amount numeric, p_expected_basis text, p_instructions text, p_package_id uuid DEFAULT NULL::uuid, p_expected_package_revision bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_package app_private.cleaning_package%rowtype;
  v_actor uuid := auth.uid();
  v_existing public.booking%rowtype;
  v_property public.property%rowtype;
  v_provider_status text;
  v_hourly_rate numeric;
  v_daily_rate numeric;
  v_rate numeric;
  v_basis text;
  v_amount numeric(12,2);
  v_seconds numeric;
  v_minutes integer;
  v_local_start timestamp;
  v_local_end timestamp;
  v_instructions text := coalesce(p_instructions, '');
  v_booking_id uuid;
begin
  if v_actor is null or not exists (
    select 1 from public.user_account a
    where a.user_id = v_actor and a.role = 'owner'
  ) then
    raise exception 'Property Owner authentication is required'
      using errcode = '42501';
  end if;
  if p_client_request_id is null or p_provider_id is null or
     p_property_id is null or p_service_type_id is null or
     p_start_at is null or p_end_at is null or
     p_expected_amount is null or p_expected_basis is null then
    raise exception 'Required booking fields are missing'
      using errcode = '23514';
  end if;

  select * into v_existing from public.booking b
  where b.owner_id = v_actor and
        b.client_request_id = p_client_request_id;
  if found then
    if v_existing.package_id is distinct from p_package_id or
       (p_package_id is not null and v_existing.package_revision is distinct from p_expected_package_revision) or
       v_existing.provider_id <> p_provider_id or
       v_existing.property_id <> p_property_id or
       v_existing.service_type_id <> p_service_type_id or
       v_existing.requested_start_at <> p_start_at or
       v_existing.requested_end_at <> p_end_at or
       v_existing.instructions <> v_instructions or
       v_existing.quoted_amount is distinct from p_expected_amount or
       v_existing.quote_basis is distinct from p_expected_basis then
      raise exception 'Request token was reused with different details'
        using errcode = '23514';
    end if;
    return jsonb_build_object('created', true,
      'booking_id', v_existing.booking_id, 'reused', true,
      'quoted_amount', v_existing.quoted_amount,
      'quote_basis', v_existing.quote_basis,
      'quote_currency', v_existing.quote_currency);
  end if;

  if p_start_at <= now() or p_end_at <= p_start_at then
    return jsonb_build_object('created', false, 'reason', 'invalid_interval');
  end if;
  v_seconds := extract(epoch from (p_end_at - p_start_at));
  if mod(v_seconds, 60) <> 0 or v_seconds < 60 or v_seconds > 28800 then
    return jsonb_build_object('created', false, 'reason', 'invalid_duration');
  end if;
  v_minutes := (v_seconds / 60)::integer;

  -- Lock the Provider before reading their current rate and operational data.
  -- A later provider-rate edit does not alter this Booking's snapshot.
  select p.approval_status, p.hourly_rate, p.daily_rate
    into v_provider_status, v_hourly_rate, v_daily_rate
  from public.provider_profile p
  where p.provider_id = p_provider_id for update;
  if v_provider_status is distinct from 'approved' then
    return jsonb_build_object('created', false,
                              'reason', 'provider_not_approved');
  end if;

  if p_package_id is not null then
    select * into v_package from app_private.cleaning_package k
     where k.package_id=p_package_id and k.provider_id=p_provider_id and k.service_type_id=p_service_type_id
       and k.enabled and k.duration_minutes=v_minutes and
       k.service_kind=(select app_private.cleaning_service_kind(s.name) from public.service_type s where s.service_type_id=p_service_type_id);
    if not found then return jsonb_build_object('created',false,'reason','package_unavailable');end if;
    if p_expected_package_revision is null or v_package.revision<>p_expected_package_revision then
      return jsonb_build_object('created',false,'reason','package_changed');end if;
    v_basis:='package';v_rate:=v_package.total_price;v_amount:=v_package.total_price;
  else
  if v_minutes = 480 and v_daily_rate > 0 then
    v_basis := 'daily';
    v_rate := v_daily_rate;
    v_amount := v_daily_rate;
  elsif v_hourly_rate > 0 then
    v_basis := 'hourly';
    v_rate := v_hourly_rate;
    v_amount := round(v_hourly_rate * v_minutes / 60, 2);
  else
    return jsonb_build_object('created', false,
                              'reason', 'rate_unavailable');
  end if;
  end if;
  if v_amount <= 0 or p_expected_amount <> v_amount or
     p_expected_basis <> v_basis then
    return jsonb_build_object('created', false, 'reason', 'price_changed');
  end if;

  select * into v_property from public.property p
  where p.property_id = p_property_id and p.owner_id = v_actor;
  if not found then
    return jsonb_build_object('created', false, 'reason', 'property');
  end if;
  v_local_start := p_start_at at time zone 'Asia/Kuala_Lumpur';
  v_local_end := p_end_at at time zone 'Asia/Kuala_Lumpur';
  -- 071: no rental-unit cleaning window; a request must still finish on its start date (MYT).
  if v_local_start::date <> v_local_end::date then
    return jsonb_build_object('created', false, 'reason', 'same_day_required');
  end if;
  if not exists (
    select 1 from public.provider_capability c
    where c.provider_id = p_provider_id and
          c.service_type_id = p_service_type_id
  ) then
    return jsonb_build_object('created', false, 'reason', 'service_type');
  end if;
  if exists (
    select 1 from public.provider_unavailable_date d
    where d.provider_id = p_provider_id and
          d.unavailable_on = v_local_start::date
  ) or not exists (
    select 1 from public.provider_weekly_slot s
    where s.provider_id = p_provider_id and
          s.weekday = extract(isodow from v_local_start)::integer and
          s.end_time - s.start_time >= interval '2 hours' and
          s.start_time <= v_local_start::time and
          s.end_time >= v_local_end::time
  ) then
    return jsonb_build_object('created', false, 'reason', 'availability');
  end if;
  if exists (
    select 1 from public.booking other
    where other.provider_id = p_provider_id and
          other.current_status in ('Accepted', 'In Progress') and
          other.requested_start_at < p_end_at and
          p_start_at < other.requested_end_at
  ) then
    return jsonb_build_object('created', false, 'reason', 'slot_conflict');
  end if;

  insert into public.booking (
    owner_id, provider_id, property_id, service_type_id,
    requested_start_at, requested_end_at, instructions,
    current_status, client_request_id, quote_basis, quoted_rate,
    quoted_duration_minutes, quoted_amount,
    package_id,package_revision,cleaner_count,duration_minutes,package_scope
  ) values (
    v_actor, p_provider_id, p_property_id, p_service_type_id,
    p_start_at, p_end_at, v_instructions,
    'Pending', p_client_request_id, v_basis, v_rate,
    v_minutes, v_amount,
    v_package.package_id,v_package.revision,v_package.cleaner_count,v_package.duration_minutes,v_package.package_scope
  ) on conflict (owner_id, client_request_id) do nothing
  returning booking_id into v_booking_id;

  if v_booking_id is null then
    select * into v_existing from public.booking b
    where b.owner_id = v_actor and
          b.client_request_id = p_client_request_id;
    if not found or v_existing.package_id is distinct from p_package_id or
       (p_package_id is not null and v_existing.package_revision is distinct from p_expected_package_revision) or
       v_existing.provider_id <> p_provider_id or
       v_existing.property_id <> p_property_id or
       v_existing.service_type_id <> p_service_type_id or
       v_existing.requested_start_at <> p_start_at or
       v_existing.requested_end_at <> p_end_at or
       v_existing.instructions <> v_instructions or
       v_existing.quoted_amount is distinct from p_expected_amount or
       v_existing.quote_basis is distinct from p_expected_basis then
      raise exception 'Request token was reused with different details'
        using errcode = '23514';
    end if;
    return jsonb_build_object('created', true,
      'booking_id', v_existing.booking_id, 'reused', true,
      'quoted_amount', v_existing.quoted_amount,
      'quote_basis', v_existing.quote_basis,
      'quote_currency', v_existing.quote_currency);
  end if;
  return jsonb_build_object('created', true,
    'booking_id', v_booking_id, 'reused', false,
    'quoted_amount', v_amount, 'quote_basis', v_basis,
    'quote_currency', 'MYR');
end;
$function$;

-- Eligible Provider search
CREATE OR REPLACE FUNCTION app_private.find_eligible_providers_core(p_property_id uuid, p_service_type_id uuid, p_start_at timestamp with time zone, p_end_at timestamp with time zone, p_cleaner_count integer DEFAULT NULL::integer)
 RETURNS TABLE(provider_id uuid, bio text, service_area text, hourly_rate numeric, daily_rate numeric, rating_average numeric, completed_job_count integer, quote_basis text, quoted_amount numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
  v_property public.property%rowtype;
  v_start timestamp;
  v_end timestamp;
  v_seconds numeric;
  v_minutes integer;
begin
  if v_actor is null or not exists (
    select 1 from public.user_account a
    where a.user_id = v_actor and a.role = 'owner'
  ) then
    raise exception 'Property Owner authentication is required'
      using errcode = '42501';
  end if;
  if p_property_id is null or p_service_type_id is null or
     p_start_at is null or p_end_at is null or
     p_start_at <= now() or p_end_at <= p_start_at then
    raise exception 'Select a valid future cleaning interval'
      using errcode = '23514';
  end if;
  v_seconds := extract(epoch from (p_end_at - p_start_at));
  if mod(v_seconds, 60) <> 0 or v_seconds < 60 or v_seconds > 28800 then
    raise exception 'Select a service duration up to eight hours'
      using errcode = '23514';
  end if;
  v_minutes := (v_seconds / 60)::integer;
  select * into v_property from public.property p
  where p.property_id = p_property_id and p.owner_id = v_actor;
  if not found then
    raise exception 'Rental unit is not owned by this account'
      using errcode = '42501';
  end if;
  v_start := p_start_at at time zone 'Asia/Kuala_Lumpur';
  v_end := p_end_at at time zone 'Asia/Kuala_Lumpur';
  -- 071: no rental-unit cleaning window; same-day rule only.
  if v_start::date <> v_end::date then
    return;
  end if;

  return query
  select p.provider_id, p.bio, p.service_area, p.hourly_rate,
         p.daily_rate, p.rating_average, p.completed_job_count,
         case when p_cleaner_count is not null then 'package' when v_minutes = 480 and p.daily_rate > 0
           then 'daily' else 'hourly' end,
         case when p_cleaner_count is not null then k.total_price when v_minutes = 480 and p.daily_rate > 0
           then p.daily_rate
           else round(p.hourly_rate * v_minutes / 60, 2) end
  from public.provider_profile p
  left join app_private.cleaning_package k on p_cleaner_count is not null and k.provider_id=p.provider_id
    and k.service_type_id=p_service_type_id and k.duration_minutes=v_minutes and k.cleaner_count=p_cleaner_count and k.enabled
    and k.service_kind=(select app_private.cleaning_service_kind(s.name) from public.service_type s where s.service_type_id=p_service_type_id)
  where p.approval_status = 'approved'
    and ((p_cleaner_count is not null and k.package_id is not null) or (p_cleaner_count is null and (
      (v_minutes = 480 and (p.daily_rate > 0 or p.hourly_rate > 0)) or
      (v_minutes < 480 and p.hourly_rate > 0 and
        round(p.hourly_rate * v_minutes / 60, 2) > 0)
    )))
    and exists (
      select 1 from public.provider_capability c
      where c.provider_id = p.provider_id and
            c.service_type_id = p_service_type_id
    )
    and not exists (
      select 1 from public.provider_unavailable_date d
      where d.provider_id = p.provider_id and
            d.unavailable_on = v_start::date
    )
    and exists (
      select 1 from public.provider_weekly_slot s
      where s.provider_id = p.provider_id and
            s.weekday = extract(isodow from v_start)::integer and
            s.end_time - s.start_time >= interval '2 hours' and
            s.start_time <= v_start::time and s.end_time >= v_end::time
    )
    and not exists (
      select 1 from public.booking b
      where b.provider_id = p.provider_id and
            b.current_status in ('Accepted', 'In Progress') and
            b.requested_start_at < p_end_at and
            p_start_at < b.requested_end_at
    )
  order by p.provider_id;
end;
$function$;

-- Alternative times (Provider weekly hours only)
CREATE OR REPLACE FUNCTION app_private.find_provider_matches_core(p_property_id uuid, p_service_type_id uuid, p_start_at timestamp with time zone, p_end_at timestamp with time zone, p_cleaner_count integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare prop public.property%rowtype;loc jsonb;current_rows jsonb;alternatives jsonb;duration interval;current_ids uuid[];
begin
 -- Run the original validation even when location has not been supplied.
 select coalesce(array_agg(e.provider_id),'{}'::uuid[]) into current_ids
 from app_private.find_eligible_providers_core(p_property_id,p_service_type_id,p_start_at,p_end_at,p_cleaner_count)e
 where app_private.location_gate(p_property_id,e.provider_id) is null;
 select * into prop from public.property where property_id=p_property_id and owner_id=auth.uid();
 if not found then raise exception 'Property unavailable' using errcode='42501';end if;
 loc:=public.my_property_location(p_property_id);
 if not(loc?'area_id') then return jsonb_build_object('location_required',true,'current','[]'::jsonb,'alternatives','[]'::jsonb);end if;
 duration:=p_end_at-p_start_at;
 with candidates as (
  select to_jsonb(e)||jsonb_build_object('full_name',p.full_name,
    'distance_km',app_private.provider_distance(p_property_id,p.provider_id),
    'active_job_count',(select count(*) from public.booking b where b.provider_id=p.provider_id
     and b.current_status in('Accepted','In Progress') and b.requested_start_at<p_start_at+interval '7 days'
     and b.requested_end_at>p_start_at)) as item
  from app_private.find_eligible_providers_core(p_property_id,p_service_type_id,p_start_at,p_end_at,p_cleaner_count)e
  join public.provider_profile p using(provider_id)
  where app_private.location_gate(p_property_id,p.provider_id) is null
  order by p.rating_average desc nulls last,p.provider_id limit 250
 ), scored as (
  select item,
   (case when item->>'distance_km' is null then .5
    when max((item->>'distance_km')::numeric)over()=min((item->>'distance_km')::numeric)over() then .5
    else 1-((item->>'distance_km')::numeric-min((item->>'distance_km')::numeric)over())/
      nullif(max((item->>'distance_km')::numeric)over()-min((item->>'distance_km')::numeric)over(),0) end
   +case when max(coalesce((item->>'rating_average')::numeric,3))over()=min(coalesce((item->>'rating_average')::numeric,3))over() then .5
    else (coalesce((item->>'rating_average')::numeric,3)-min(coalesce((item->>'rating_average')::numeric,3))over())/
      nullif(max(coalesce((item->>'rating_average')::numeric,3))over()-min(coalesce((item->>'rating_average')::numeric,3))over(),0) end
   +case when max((item->>'active_job_count')::numeric)over()=min((item->>'active_job_count')::numeric)over() then .5
    else 1-((item->>'active_job_count')::numeric-min((item->>'active_job_count')::numeric)over())/
      nullif(max((item->>'active_job_count')::numeric)over()-min((item->>'active_job_count')::numeric)over(),0) end)/3 as score
  from candidates
 ) select coalesce(jsonb_agg(item order by score desc,item->>'provider_id'),'[]'::jsonb) into current_rows
 from (select * from scored order by score desc,item->>'provider_id' limit 20)x;

 with providers as (
  select p.*,k.total_price as package_price from public.provider_profile p
  left join app_private.cleaning_package k on p_cleaner_count is not null and k.provider_id=p.provider_id
   and k.service_type_id=p_service_type_id and k.duration_minutes=extract(epoch from duration)/60
   and k.cleaner_count=p_cleaner_count and k.enabled
   and k.service_kind=(select app_private.cleaning_service_kind(s.name) from public.service_type s where s.service_type_id=p_service_type_id)
  where p.approval_status='approved' and app_private.location_gate(p_property_id,p.provider_id) is null
   and not(p.provider_id=any(current_ids))
   and exists(select 1 from public.provider_capability c where c.provider_id=p.provider_id and c.service_type_id=p_service_type_id)
   and ((p_cleaner_count is not null and k.package_id is not null) or (p_cleaner_count is null and
    ((duration=interval '8 hours' and (p.daily_rate>0 or p.hourly_rate>0)) or (duration<interval '8 hours' and p.hourly_rate>0))))
  order by p.rating_average desc nulls last,p.provider_id limit 250
 ), offers as (
  select p.*,w.start_at,w.start_at+duration as end_at,
    case when p_cleaner_count is not null then 'package' when duration=interval '8 hours' and p.daily_rate>0 then 'daily' else 'hourly' end as basis,
    case when p_cleaner_count is not null then p.package_price when duration=interval '8 hours' and p.daily_rate>0 then p.daily_rate
     else round(p.hourly_rate*(extract(epoch from duration)/3600),2) end as amount
  from providers p cross join lateral (
   select t at time zone 'Asia/Kuala_Lumpur' as start_at
   from public.provider_weekly_slot s cross join generate_series(0,6)d
   cross join lateral generate_series(
    ((p_start_at at time zone 'Asia/Kuala_Lumpur')::date+d)+s.start_time,
    (((p_start_at at time zone 'Asia/Kuala_Lumpur')::date+d)+s.end_time)-duration,
    interval '30 minutes')t
   where s.provider_id=p.provider_id and s.end_time-s.start_time>=interval '2 hours'
    and s.weekday=extract(isodow from t)::integer
    and t at time zone 'Asia/Kuala_Lumpur'>now()
    and t at time zone 'Asia/Kuala_Lumpur'<>p_start_at
    and t::date=(t+duration)::date
    and not exists(select 1 from public.provider_unavailable_date u where u.provider_id=p.provider_id and u.unavailable_on=t::date)
    and not exists(select 1 from public.booking b where b.provider_id=p.provider_id
      and b.current_status in('Accepted','In Progress') and b.requested_start_at<(t at time zone 'Asia/Kuala_Lumpur')+duration
      and (t at time zone 'Asia/Kuala_Lumpur')<b.requested_end_at)
   order by abs(extract(epoch from ((t at time zone 'Asia/Kuala_Lumpur')-p_start_at))),t limit 1
  )w
 ) select coalesce(jsonb_agg(item order by difference,item->>'provider_id'),'[]'::jsonb) into alternatives from (
  select jsonb_build_object('provider_id',p.provider_id,'full_name',p.full_name,'bio',p.bio,
   'service_area',(select name from app_private.service_area where id=loc->>'area_id'),
   'hourly_rate',p.hourly_rate,'daily_rate',p.daily_rate,'rating_average',p.rating_average,
   'completed_job_count',p.completed_job_count,'quote_basis',p.basis,'quoted_amount',p.amount,
   'distance_km',app_private.provider_distance(p_property_id,p.provider_id),
   'start_at',p.start_at,'end_at',p.end_at) as item,
   abs(extract(epoch from (p.start_at-p_start_at))) as difference
  from offers p where p.amount>0 order by difference,p.rating_average desc nulls last,p.provider_id limit 3
 )x;
 if p_cleaner_count is not null then
  select coalesce(jsonb_agg(e.item||jsonb_build_object('package_id',k.package_id,'package_revision',k.revision,
   'cleaner_count',k.cleaner_count,'duration_minutes',k.duration_minutes,'package_scope',k.package_scope,'total_price',k.total_price)
   order by e.position),'[]'::jsonb) into current_rows
  from jsonb_array_elements(current_rows) with ordinality e(item,position)
  join app_private.cleaning_package k on k.provider_id=(e.item->>'provider_id')::uuid and k.service_type_id=p_service_type_id
   and k.duration_minutes=extract(epoch from duration)/60 and k.cleaner_count=p_cleaner_count and k.enabled;
  select coalesce(jsonb_agg(e.item||jsonb_build_object('package_id',k.package_id,'package_revision',k.revision,
   'cleaner_count',k.cleaner_count,'duration_minutes',k.duration_minutes,'package_scope',k.package_scope,'total_price',k.total_price)
   order by e.position),'[]'::jsonb) into alternatives
  from jsonb_array_elements(alternatives) with ordinality e(item,position)
  join app_private.cleaning_package k on k.provider_id=(e.item->>'provider_id')::uuid and k.service_type_id=p_service_type_id
   and k.duration_minutes=extract(epoch from duration)/60 and k.cleaner_count=p_cleaner_count and k.enabled;
 end if;
 return jsonb_build_object('location_required',false,'area_name',loc->>'area_name','current',current_rows,'alternatives',alternatives);
end;$function$;

-- Provider acceptance recheck
CREATE OR REPLACE FUNCTION app_private.accept_pending_booking(p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
  v_provider_id uuid;
  v_approval_status text;
  v_booking public.booking%rowtype;
  v_property public.property%rowtype;
  v_local_start timestamp;
  v_local_end timestamp;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select b.provider_id into v_provider_id from public.booking b
    where b.booking_id = p_booking_id;
  if v_provider_id is null or v_provider_id <> v_actor then
    raise exception 'Booking is not assigned to this provider'
      using errcode = '42501';
  end if;

  select p.approval_status into v_approval_status
    from public.provider_profile p
    where p.provider_id = v_provider_id for update;
  if v_approval_status is distinct from 'approved' then
    return jsonb_build_object('accepted', false,
                              'reason', 'provider_not_approved');
  end if;
  select * into v_booking from public.booking b
    where b.booking_id = p_booking_id for update;
  if not found or v_booking.provider_id <> v_actor or
     v_booking.current_status <> 'Pending' then
    return jsonb_build_object('accepted', false, 'reason', 'not_pending');
  end if;

  select * into v_property from public.property p
    where p.property_id = v_booking.property_id;
  if not found or v_property.owner_id <> v_booking.owner_id then
    return jsonb_build_object('accepted', false, 'reason', 'property');
  end if;
  v_local_start := v_booking.requested_start_at at time zone 'Asia/Kuala_Lumpur';
  v_local_end := v_booking.requested_end_at at time zone 'Asia/Kuala_Lumpur';
  -- Recheck wall-clock time after acquiring locks, including any lock wait.
  if v_booking.requested_start_at <= clock_timestamp() then
    return jsonb_build_object('accepted', false, 'reason', 'request_expired');
  end if;
  -- 071: no rental-unit cleaning window; working hours, days off and conflicts are checked below.
  if v_local_start::date <> v_local_end::date then
    return jsonb_build_object('accepted', false, 'reason', 'same_day_required');
  end if;

  if exists (
    select 1 from public.provider_unavailable_date d
    where d.provider_id = v_provider_id and
          d.unavailable_on = v_local_start::date
  ) or not exists (
    select 1 from public.provider_weekly_slot s
    where s.provider_id = v_provider_id and
          s.weekday = extract(isodow from v_local_start)::integer and
          s.end_time - s.start_time >= interval '2 hours' and
          s.start_time <= v_local_start::time and
          s.end_time >= v_local_end::time
  ) then
    return jsonb_build_object('accepted', false, 'reason', 'availability');
  end if;
  if not exists (
    select 1 from public.provider_capability c
    where c.provider_id = v_provider_id and
          c.service_type_id = v_booking.service_type_id
  ) then
    return jsonb_build_object('accepted', false, 'reason', 'service_type');
  end if;
  if exists (
    select 1 from public.booking other
    where other.provider_id = v_provider_id and
          other.booking_id <> p_booking_id and
          other.current_status in ('Accepted', 'In Progress') and
          other.requested_start_at < v_booking.requested_end_at and
          v_booking.requested_start_at < other.requested_end_at
  ) then
    return jsonb_build_object('accepted', false, 'reason', 'slot_conflict');
  end if;

  update public.booking set current_status = 'Accepted'
    where booking_id = p_booking_id;
  insert into public.booking_status_history
    (booking_id, changed_by_user_id, previous_status, new_status)
  values (p_booking_id, v_actor, 'Pending', 'Accepted');
  return jsonb_build_object('accepted', true, 'status', 'Accepted');
end;
$function$;

-- Pending-request revision
CREATE OR REPLACE FUNCTION public.revise_pending_booking(p_booking_id uuid, p_start_at timestamp with time zone, p_end_at timestamp with time zone, p_instructions text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
  v_provider_id uuid;
  v_booking public.booking%rowtype;
  v_property public.property%rowtype;
  v_start timestamp;
  v_end timestamp;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select b.provider_id into v_provider_id from public.booking b
    where b.booking_id = p_booking_id;
  if v_provider_id is null then
    raise exception 'Booking not found' using errcode = 'P0002';
  end if;
  perform 1 from public.provider_profile p
    where p.provider_id = v_provider_id for update;
  select * into v_booking from public.booking b
    where b.booking_id = p_booking_id for update;
  if v_booking.owner_id <> v_actor or
     v_booking.current_status <> 'Pending' then
    raise exception 'Only the owner can revise a Pending booking'
      using errcode = '42501';
  end if;
  if p_start_at is null or p_end_at is null or
     p_start_at <= now() or p_end_at <= p_start_at then
    return jsonb_build_object('revised', false, 'reason', 'invalid_interval');
  end if;
  select * into v_property from public.property p
    where p.property_id = v_booking.property_id;
  v_start := p_start_at at time zone 'Asia/Kuala_Lumpur';
  v_end := p_end_at at time zone 'Asia/Kuala_Lumpur';
  -- 071: no rental-unit cleaning window; same-day rule only.
  if v_start::date <> v_end::date then
    return jsonb_build_object('revised', false, 'reason', 'same_day_required');
  end if;
  if exists (
    select 1 from public.provider_unavailable_date d
    where d.provider_id = v_provider_id and
          d.unavailable_on = v_start::date
  ) or not exists (
    select 1 from public.provider_weekly_slot s
    where s.provider_id = v_provider_id and
          s.weekday = extract(isodow from v_start)::integer and
          s.start_time <= v_start::time and
          s.end_time >= v_end::time
  ) then
    return jsonb_build_object('revised', false, 'reason', 'availability');
  end if;
  if not exists (
    select 1 from public.provider_capability c
    where c.provider_id = v_provider_id and
          c.service_type_id = v_booking.service_type_id
  ) then
    return jsonb_build_object('revised', false, 'reason', 'service_type');
  end if;
  if exists (
    select 1 from public.booking other
    where other.provider_id = v_provider_id and
          other.booking_id <> p_booking_id and
          other.current_status in ('Accepted', 'In Progress') and
          other.requested_start_at < p_end_at and
          p_start_at < other.requested_end_at
  ) then
    return jsonb_build_object('revised', false, 'reason', 'slot_conflict');
  end if;
  update public.booking
    set requested_start_at = p_start_at,
        requested_end_at = p_end_at,
        instructions = coalesce(p_instructions, '')
    where booking_id = p_booking_id;
  return jsonb_build_object('revised', true, 'status', 'Pending');
end;
$function$;

-- Rental unit editor
CREATE OR REPLACE FUNCTION public.save_my_property(p_property_id uuid, p_revision bigint, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid();v_revision bigint;
begin
 if p_revision is null or p_revision<1 or jsonb_typeof(p_input) is distinct from 'object' or
  not(p_input ?& array['unit_name','building_name','address','bedrooms','size_sqft']) or
  exists(select 1 from jsonb_object_keys(p_input) k where k not in
    ('unit_name','building_name','address','bedrooms','size_sqft','cleaning_window_start','cleaning_window_end')) then
   raise exception 'Invalid property fields' using errcode='22023';end if;
 if jsonb_typeof(p_input->'unit_name') is distinct from 'string' or
  jsonb_typeof(p_input->'building_name') is distinct from 'string' or
  jsonb_typeof(p_input->'address') is distinct from 'string' or
  jsonb_typeof(p_input->'bedrooms') is distinct from 'number' or
  jsonb_typeof(p_input->'size_sqft') is distinct from 'number' or
  length(btrim(p_input->>'unit_name')) not between 1 and 100 or
  length(btrim(p_input->>'building_name')) not between 1 and 150 or
  length(btrim(p_input->>'address')) not between 1 and 500 or
  (p_input->>'bedrooms') !~ '^[0-9]+$' or (p_input->>'size_sqft') !~ '^[0-9]+$' or
  (p_input->>'bedrooms')::numeric not between 1 and 100 or
  (p_input->>'size_sqft')::numeric not between 1 and 1000000 then
   raise exception 'Invalid property values' using errcode='22023';end if;
 -- 071: cleaning_window_start/end are accepted from older app builds but ignored.
 select property_revision into v_revision from public.property where property_id=p_property_id and owner_id=v_actor
  and exists(select 1 from public.user_account where user_id=v_actor and role='owner') for update;
 if not found then raise exception 'Property unavailable' using errcode='42501';end if;
 if v_revision<>p_revision then raise exception 'Property changed. Reload before saving' using errcode='40001';end if;
 update public.property set unit_name=btrim(p_input->>'unit_name'),building_name=btrim(p_input->>'building_name'),
  address=btrim(p_input->>'address'),bedrooms=(p_input->>'bedrooms')::integer,size_sqft=(p_input->>'size_sqft')::integer
  where property_id=p_property_id and owner_id=v_actor;
 return public.my_property(p_property_id);
end;$function$;

-- The window lock no longer protects anything.
drop trigger if exists lock_property_window_before on public.property;
drop function if exists public.lock_property_window_change();

comment on column public.property.cleaning_window_start is
 'Deprecated by migration 071. Not enforced; retained for older app builds and history.';
comment on column public.property.cleaning_window_end is
 'Deprecated by migration 071. Not enforced; retained for older app builds and history.';
