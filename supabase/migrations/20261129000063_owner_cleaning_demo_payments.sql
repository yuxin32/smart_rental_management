-- Migration 063: explicit DEMO payments, separate from actual Tenant payments and future gateways.
-- No funds move. Only an owning Owner may simulate payment after Completed.
create table app_private.cleaning_demo_payment_attempt (
  attempt_id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.booking(booking_id) on delete restrict,
  owner_id uuid not null references public.user_account(user_id) on delete restrict,
  provider_id uuid not null references public.provider_profile(provider_id) on delete restrict,
  client_request_id uuid not null,
  payment_method text not null check (payment_method in ('card','fpx','ewallet')),
  amount_minor integer not null check (amount_minor > 0),
  currency text not null default 'MYR' check (currency='MYR'),
  simulation boolean not null default true check (simulation),
  status text not null default 'pending' check (status in ('pending','paid','failed','cancelled')),
  created_at timestamptz not null default clock_timestamp(),
  resolved_at timestamptz,
  paid_at timestamptz,
  unique (owner_id,client_request_id),
  check ((status='pending') = (resolved_at is null)),
  check ((status='paid') = (paid_at is not null))
);
create unique index cleaning_demo_one_active_booking
  on app_private.cleaning_demo_payment_attempt(booking_id) where status in ('pending','paid');
create index cleaning_demo_payment_history
  on app_private.cleaning_demo_payment_attempt(booking_id,created_at desc,attempt_id desc);
alter table app_private.cleaning_demo_payment_attempt enable row level security;
revoke all on app_private.cleaning_demo_payment_attempt from public,anon,authenticated,service_role;

create function app_private.require_cleaning_demo_environment()
returns void language plpgsql stable set search_path='' as $$
begin
  if not exists(select 1 from public.app_deployment_environment where singleton and environment='staging') then
    raise exception 'Demo payments require a Staging environment' using errcode='42501';
  end if;
end;$$;
revoke all on function app_private.require_cleaning_demo_environment() from public,anon,authenticated,service_role;

create function app_private.cleaning_demo_quote_minor(p_amount numeric,p_currency text)
returns integer language sql immutable set search_path='' as $$
  select case when p_currency='MYR' and p_amount>0 and p_amount<=21474836.47
    and p_amount*100=trunc(p_amount*100) then (p_amount*100)::integer else 0 end;
$$;
revoke all on function app_private.cleaning_demo_quote_minor(numeric,text) from public,anon,authenticated,service_role;

create function public.cleaning_demo_payment_status(p_booking_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare b public.booking%rowtype; a app_private.cleaning_demo_payment_attempt%rowtype; actor uuid:=auth.uid();
begin
  perform app_private.require_cleaning_demo_environment();
  select bk.* into b from public.booking bk join public.user_account u on u.user_id=actor
    where bk.booking_id=p_booking_id and ((bk.owner_id=actor and u.role='owner')
      or (bk.provider_id=actor and u.role='provider'));
  if not found then raise exception 'Booking participant required' using errcode='42501';end if;
  select * into a from app_private.cleaning_demo_payment_attempt where booking_id=b.booking_id
    order by created_at desc,attempt_id desc limit 1;
  return jsonb_build_object('booking_id',b.booking_id,'mode','demo','simulation',true,
    'status',coalesce(a.status,'unpaid'),'attempt_id',a.attempt_id,
    'amount_minor',coalesce(a.amount_minor,app_private.cleaning_demo_quote_minor(b.quoted_amount,b.quote_currency)),
    'currency','MYR','payment_method',a.payment_method,
    'reference',case when a.attempt_id is not null then 'DEMO-'||a.attempt_id::text end,
    'paid_at',a.paid_at,'updated_at',coalesce(a.resolved_at,a.created_at));
end;$$;
revoke all on function public.cleaning_demo_payment_status(uuid) from public,anon,authenticated,service_role;
grant execute on function public.cleaning_demo_payment_status(uuid) to authenticated;

create function public.begin_cleaning_demo_payment(p_booking_id uuid,p_payment_method text,p_client_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.booking%rowtype; a app_private.cleaning_demo_payment_attempt%rowtype;
  prior app_private.cleaning_demo_payment_attempt%rowtype; actor uuid:=auth.uid(); minor integer;
begin
  perform app_private.require_cleaning_demo_environment();
  if p_client_request_id is null or p_payment_method is null or p_payment_method not in ('card','fpx','ewallet') then
    raise exception 'Choose a supported demo payment method and request token' using errcode='22023';end if;
  select bk.* into b from public.booking bk join public.user_account u on u.user_id=actor and u.role='owner'
    where bk.booking_id=p_booking_id and bk.owner_id=actor for update of bk;
  if not found then raise exception 'Booking Owner required' using errcode='42501';end if;
  if b.current_status<>'Completed' then
    raise exception 'Complete the cleaning before demo payment' using errcode='22023';end if;
  -- The same request after a lost response must never create a second attempt.
  select * into prior from app_private.cleaning_demo_payment_attempt
    where owner_id=actor and client_request_id=p_client_request_id;
  if found then
    if prior.booking_id<>b.booking_id or prior.payment_method<>p_payment_method then
      raise exception 'Demo payment retry details changed' using errcode='PT409';end if;
    return public.cleaning_demo_payment_status(b.booking_id);
  end if;
  select * into a from app_private.cleaning_demo_payment_attempt where booking_id=b.booking_id
    order by created_at desc,attempt_id desc limit 1 for update;
  if found and a.status in ('pending','paid') then
    return public.cleaning_demo_payment_status(b.booking_id);
  end if;
  minor:=app_private.cleaning_demo_quote_minor(b.quoted_amount,b.quote_currency);
  if minor=0 then raise exception 'A saved positive MYR quote is required' using errcode='22023';end if;
  insert into app_private.cleaning_demo_payment_attempt(booking_id,owner_id,provider_id,client_request_id,
    payment_method,amount_minor,created_at)
  values(b.booking_id,actor,b.provider_id,p_client_request_id,p_payment_method,coalesce(a.amount_minor,minor),
    greatest(clock_timestamp(),a.created_at+interval '1 microsecond'));
  return public.cleaning_demo_payment_status(b.booking_id);
end;$$;
revoke all on function public.begin_cleaning_demo_payment(uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.begin_cleaning_demo_payment(uuid,text,uuid) to authenticated;

create function public.finish_cleaning_demo_payment(p_attempt_id uuid,p_result text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a app_private.cleaning_demo_payment_attempt%rowtype; b public.booking%rowtype;
  actor uuid:=auth.uid(); bid uuid;
begin
  perform app_private.require_cleaning_demo_environment();
  if p_result is null or p_result not in ('paid','failed','cancelled') then
    raise exception 'Choose a demo result' using errcode='22023';end if;
  select booking_id into bid from app_private.cleaning_demo_payment_attempt where attempt_id=p_attempt_id;
  select bk.* into b from public.booking bk join public.user_account u on u.user_id=actor and u.role='owner'
    where bk.booking_id=bid and bk.owner_id=actor for update of bk;
  if not found then raise exception 'Booking Owner required' using errcode='42501';end if;
  if b.current_status<>'Completed' then
    raise exception 'Complete the cleaning before demo payment' using errcode='22023';end if;
  select * into a from app_private.cleaning_demo_payment_attempt where attempt_id=p_attempt_id for update;
  -- Terminal outcomes are immutable. Duplicated/late callbacks return current truth.
  if a.status='pending' then
    update app_private.cleaning_demo_payment_attempt set status=p_result,resolved_at=clock_timestamp(),
      paid_at=case when p_result='paid' then clock_timestamp() end where attempt_id=a.attempt_id;
  end if;
  return public.cleaning_demo_payment_status(b.booking_id);
end;$$;
revoke all on function public.finish_cleaning_demo_payment(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.finish_cleaning_demo_payment(uuid,text) to authenticated;
