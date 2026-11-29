-- Admin review and Provider resubmission. Existing approvals/bookings are retained.
alter table public.provider_profile
 add column application_submitted_at timestamptz,
 add column approval_reviewed_at timestamptz,
 add column approval_reviewed_by uuid references public.user_account(user_id),
 add column approval_change_reason text check(length(approval_change_reason)<=1000);
-- Existing accounts use their recorded creation time, not the upgrade date.
alter table public.provider_profile alter column application_submitted_at set default now();

create table app_private.provider_application_event (
 event_id uuid primary key default gen_random_uuid(),
 provider_id uuid not null references public.provider_profile(provider_id),
 actor_id uuid not null references public.user_account(user_id),
 action text not null check(action in('approved','changes_requested','resubmitted')),
 reason text check(length(reason)<=1000),
 checklist text[] not null default '{}',
 reviewed_token text not null,
 created_at timestamptz not null default clock_timestamp()
);
alter table app_private.provider_application_event enable row level security;
revoke all on app_private.provider_application_event from public,anon,authenticated,service_role;
create index provider_application_queue on public.provider_profile(approval_status,application_submitted_at desc,provider_id desc);

create function app_private.require_provider_reviewer() returns void
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_admin() or not exists(
  select 1 from public.user_account where user_id=auth.uid() and role='admin' and account_status='active') then
  raise exception 'Active administrator required' using errcode='42501';end if;
end;$$;
revoke all on function app_private.require_provider_reviewer() from public,anon,authenticated,service_role;

create function app_private.guard_provider_review_fields() returns trigger
language plpgsql set search_path='' as $$
begin
 if current_user<>'postgres' and (
  (tg_op='INSERT' and (new.application_submitted_at is distinct from now() or new.approval_reviewed_at is not null or new.approval_reviewed_by is not null or new.approval_change_reason is not null)) or
  (tg_op='UPDATE' and (new.application_submitted_at is distinct from old.application_submitted_at or
   new.approval_reviewed_at is distinct from old.approval_reviewed_at or
   new.approval_reviewed_by is distinct from old.approval_reviewed_by or
   new.approval_change_reason is distinct from old.approval_change_reason))) then
  raise exception 'Application review fields are system-managed' using errcode='42501';end if;
 return new;
end;$$;
revoke all on function app_private.guard_provider_review_fields() from public,anon,authenticated,service_role;
create trigger guard_provider_review_fields before insert or update on public.provider_profile
 for each row execute function app_private.guard_provider_review_fields();

-- Private full application. Only checked Admin/self RPCs below expose it.
create function app_private.provider_application_data(p_provider_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r jsonb; checks jsonb; services jsonb; packages jsonb; hours jsonb; coverage jsonb;
begin
 select coalesce(jsonb_agg(jsonb_build_object('id',s.service_type_id,'name',s.name) order by s.name),'[]'::jsonb)
 into services from public.provider_capability c join public.service_type s using(service_type_id) where c.provider_id=p_provider_id;
 select coalesce(jsonb_agg(to_jsonb(k)-'provider_id' order by k.service_type_id,k.duration_minutes,k.cleaner_count),'[]'::jsonb)
 into packages from app_private.cleaning_package k where k.provider_id=p_provider_id and k.enabled;
 select coalesce(jsonb_agg(jsonb_build_object('weekday',weekday,'start_time',start_time,'end_time',end_time) order by weekday,start_time),'[]'::jsonb)
 into hours from public.provider_weekly_slot where provider_id=p_provider_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name) order by s.id),'[]'::jsonb)
 into coverage from app_private.provider_location l join app_private.service_area s on s.id=any(l.area_ids) where l.provider_id=p_provider_id;
 select jsonb_build_object('provider_id',p.provider_id,'name',coalesce(nullif(p.full_name,''),a.full_name),
  'email',u.email,'email_confirmed',u.email_confirmed_at is not null,'contact_number',a.contact_number,
  'bio',p.bio,'service_area',p.service_area,'service_origin_address',p.service_origin_address,
  'status',p.approval_status,'submitted_at',coalesce(p.application_submitted_at,a.created_at),'reviewed_at',p.approval_reviewed_at,
  'change_reason',p.approval_change_reason,'profile_revision',p.profile_revision,'account_status',a.account_status,
  'services',services,'packages',packages,'weekly_slots',hours,'coverage',coverage,
  'location_saved',exists(select 1 from app_private.provider_location l where l.provider_id=p.provider_id and l.origin_snapshot=p.service_origin_address),
  'hourly_rate',p.hourly_rate,'daily_rate',p.daily_rate)
 into r from public.provider_profile p join public.user_account a on a.user_id=p.provider_id
 join auth.users u on u.id=p.provider_id where p.provider_id=p_provider_id and a.role='provider';
 if r is null then raise exception 'Provider application unavailable' using errcode='P0002';end if;
 checks:=jsonb_build_object(
  'email',(r->>'email_confirmed')::boolean,
  'business',length(btrim(coalesce(r->>'name',''))) between 2 and 60 and
    length(regexp_replace(coalesce(r->>'contact_number',''),'[^0-9]','','g')) between 9 and 15,
  'location',length(btrim(r->>'service_area'))>0 and length(btrim(r->>'service_origin_address'))>0
    and (r->>'location_saved')::boolean and jsonb_array_length(coverage)>0,
  'services',jsonb_array_length(services)>0 and jsonb_array_length(packages)>0 and not exists(
    select 1 from app_private.cleaning_package k where k.provider_id=p_provider_id and k.enabled and not exists(
     select 1 from public.provider_capability c where c.provider_id=p_provider_id and c.service_type_id=k.service_type_id)),
  'hours',exists(select 1 from public.provider_weekly_slot s join app_private.cleaning_package k on k.provider_id=s.provider_id
    where s.provider_id=p_provider_id and k.enabled and extract(epoch from(s.end_time-s.start_time))/60>=k.duration_minutes));
 r:=r||jsonb_build_object('checks',checks,'ready',not exists(select 1 from jsonb_each_text(checks) where value<>'true') and r->>'account_status'='active');
 -- Content token includes packages, hours, email confirmation and contact, not
 -- just the profile row revision: reviewing old data can never approve new data.
 return r||jsonb_build_object('token',md5(r::text||coalesce((
   select to_jsonb(l)::text from app_private.provider_location l where l.provider_id=p_provider_id),'')));
end;$$;
revoke all on function app_private.provider_application_data(uuid) from public,anon,authenticated,service_role;

create function public.my_provider_application() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not exists(select 1 from public.user_account where user_id=auth.uid() and role='provider' and account_status='active') then
  raise exception 'Active Provider required' using errcode='42501';end if;
 return app_private.provider_application_data(auth.uid());
end;$$;
revoke all on function public.my_provider_application() from public,anon,authenticated,service_role;
grant execute on function public.my_provider_application() to authenticated;

create function public.admin_provider_application(p_provider_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform app_private.require_provider_reviewer();
 return app_private.provider_application_data(p_provider_id);
end;$$;
revoke all on function public.admin_provider_application(uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_provider_application(uuid) to authenticated;

create function public.admin_provider_application_summary() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform app_private.require_provider_reviewer();
 return (select jsonb_build_object('pending',count(*) filter(where approval_status='pending'),
  'changes_requested',count(*) filter(where approval_status='changes_requested')) from public.provider_profile);
end;$$;
revoke all on function public.admin_provider_application_summary() from public,anon,authenticated,service_role;
grant execute on function public.admin_provider_application_summary() to authenticated;

create function public.admin_provider_applications(p_status text default 'pending',p_before_at timestamptz default null,p_before_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; more boolean;
begin
 perform app_private.require_provider_reviewer();
 if p_status is null or p_status not in('pending','changes_requested','approved') or (p_before_at is null)<>(p_before_id is null) then
  raise exception 'Invalid application filter' using errcode='22023';end if;
 select coalesce(jsonb_agg(row_data order by submitted_at desc,provider_id desc),'[]'::jsonb),count(*)>20 into result,more from (
  select p.provider_id,coalesce(p.application_submitted_at,a.created_at) submitted_at,jsonb_build_object('provider_id',p.provider_id,
   'name',coalesce(nullif(p.full_name,''),a.full_name),'service_area',p.service_area,
   'status',p.approval_status,'submitted_at',coalesce(p.application_submitted_at,a.created_at)) row_data
  from public.provider_profile p join public.user_account a on a.user_id=p.provider_id
  where a.role='provider' and p.approval_status=p_status and
    (p_before_at is null or (coalesce(p.application_submitted_at,a.created_at),p.provider_id)<(p_before_at,p_before_id))
  order by coalesce(p.application_submitted_at,a.created_at) desc,p.provider_id desc limit 21) s;
 if more then result:=result-20;end if;
 return jsonb_build_object('items',result,'has_more',coalesce(more,false));
end;$$;
revoke all on function public.admin_provider_applications(text,timestamptz,uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_provider_applications(text,timestamptz,uuid) to authenticated;

create function public.review_provider_application(p_provider_id uuid,p_expected_token text,p_action text,
 p_checklist text[] default '{}',p_reason text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
 perform app_private.require_provider_reviewer();
 perform 1 from public.provider_profile where provider_id=p_provider_id for update;
 if not found then raise exception 'Application unavailable' using errcode='P0002';end if;
 perform 1 from public.user_account where user_id=p_provider_id for update;
 perform 1 from auth.users where id=p_provider_id for share;
 r:=app_private.provider_application_data(p_provider_id);
 if p_expected_token is null or r->>'token'<>p_expected_token or r->>'status'<>'pending' then
  raise exception 'Application changed. Reload before reviewing.' using errcode='PT409';end if;
 if p_action='approve' then
  if not (r->>'ready')::boolean or p_checklist is null or not(p_checklist @> array['business','location','services','hours'])
   or not(p_checklist <@ array['business','location','services','hours']) or cardinality(p_checklist)<>4 then
   raise exception 'Complete the application and all four review checks before approval' using errcode='22023';end if;
  update public.provider_profile set approval_status='approved',approval_reviewed_at=clock_timestamp(),approval_reviewed_by=auth.uid(),approval_change_reason=null
   where provider_id=p_provider_id;
 elsif p_action='request_changes' then
  if length(btrim(coalesce(p_reason,''))) not between 5 and 1000 then
   raise exception 'Explain the changes needed in 5 to 1000 characters' using errcode='22023';end if;
  update public.provider_profile set approval_status='changes_requested',approval_reviewed_at=clock_timestamp(),approval_reviewed_by=auth.uid(),approval_change_reason=btrim(p_reason)
   where provider_id=p_provider_id;
 else raise exception 'Invalid review decision' using errcode='22023';end if;
 insert into app_private.provider_application_event(provider_id,actor_id,action,reason,checklist,reviewed_token)
 values(p_provider_id,auth.uid(),case p_action when 'approve' then 'approved' else 'changes_requested' end,
  case p_action when 'request_changes' then btrim(p_reason) end,case p_action when 'approve' then p_checklist else '{}'::text[] end,p_expected_token);
 return app_private.provider_application_data(p_provider_id);
end;$$;
revoke all on function public.review_provider_application(uuid,text,text,text[],text) from public,anon,authenticated,service_role;
grant execute on function public.review_provider_application(uuid,text,text,text[],text) to authenticated;

create function public.resubmit_provider_application(p_expected_token text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
 perform 1 from public.provider_profile p join public.user_account a on a.user_id=p.provider_id
 where p.provider_id=auth.uid() and a.role='provider' and a.account_status='active' for update of p;
 if not found then raise exception 'Active Provider required' using errcode='42501';end if;
 r:=app_private.provider_application_data(auth.uid());
 if p_expected_token is null or r->>'token'<>p_expected_token or r->>'status'<>'changes_requested' then
  raise exception 'Application changed. Reload before submitting.' using errcode='PT409';end if;
 if not(r->>'ready')::boolean then raise exception 'Finish your profile, packages and working hours first' using errcode='22023';end if;
 update public.provider_profile set approval_status='pending',application_submitted_at=clock_timestamp(),
  approval_change_reason=null,approval_reviewed_at=null,approval_reviewed_by=null where provider_id=auth.uid();
 insert into app_private.provider_application_event(provider_id,actor_id,action,reviewed_token)
 values(auth.uid(),auth.uid(),'resubmitted',p_expected_token);
 return app_private.provider_application_data(auth.uid());
end;$$;
revoke all on function public.resubmit_provider_application(text) from public,anon,authenticated,service_role;
grant execute on function public.resubmit_provider_application(text) to authenticated;

notify pgrst,'reload schema';
