-- Provider editor: one transaction for profile, weekly hours, days off and avatar.
-- Existing matching, approval, booking and evidence rules stay authoritative.
alter table public.provider_profile add column avatar_path text;
alter table public.provider_profile add constraint provider_avatar_own_path check (
 avatar_path is null or avatar_path ~ ('^'||provider_id::text||'/[0-9a-f-]{36}\.jpg$'));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('provider-avatars','provider-avatars',false,1048576,array['image/jpeg']);

create function app_private.can_read_provider_avatar(p_path text)
returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists (
  select 1 from public.provider_profile p
  where p.avatar_path=p_path and (p.provider_id=auth.uid() or
    (p.approval_status='approved' and exists(select 1 from public.user_account
      where user_id=auth.uid() and role='owner'))))
 or (auth.uid() is not null and split_part(p_path,'/',1)=auth.uid()::text
   and exists(select 1 from public.user_account where user_id=auth.uid() and role='provider'));
$$;
revoke all on function app_private.can_read_provider_avatar(text) from public,anon,authenticated,service_role;
grant execute on function app_private.can_read_provider_avatar(text) to authenticated;

create policy provider_avatar_read on storage.objects for select to authenticated
 using(bucket_id='provider-avatars' and app_private.can_read_provider_avatar(name));
create policy provider_avatar_insert on storage.objects for insert to authenticated
 with check(bucket_id='provider-avatars' and name ~ ('^'||auth.uid()::text||'/[0-9a-f-]{36}\.jpg$')
  and exists(select 1 from public.user_account where user_id=auth.uid() and role='provider'));
-- No overwrites. Referenced images cannot be removed before a successful save.
create policy provider_avatar_delete on storage.objects for delete to authenticated
 using(bucket_id='provider-avatars' and split_part(name,'/',1)=auth.uid()::text
  and not exists(select 1 from public.provider_profile where provider_id=auth.uid() and avatar_path=name));

create function app_private.check_provider_avatar()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.avatar_path is not null and (tg_op='INSERT' or new.avatar_path is distinct from old.avatar_path) then
  if not exists(select 1 from storage.objects o where o.bucket_id='provider-avatars' and o.name=new.avatar_path
    and o.metadata->>'mimetype'='image/jpeg' and (o.metadata->>'size') ~ '^[0-9]+$'
    and (o.metadata->>'size')::bigint between 1 and 1048576) then
   raise exception 'Upload a valid profile photo before saving' using errcode='22023';
  end if;
 end if;
 return new;
end;$$;
revoke all on function app_private.check_provider_avatar() from public,anon,authenticated,service_role;
create trigger check_provider_avatar before insert or update on public.provider_profile
 for each row execute function app_private.check_provider_avatar();

create function public.my_provider_profile_editor()
returns jsonb language plpgsql security definer set search_path='' as $$
declare r jsonb; dates jsonb; confirmed jsonb;
begin
 -- Authenticate and serialize against acceptance and other availability edits.
 perform public.my_provider_weekly_hours();
 r:=public.my_provider_profile_with_location();
 select coalesce(jsonb_agg(unavailable_on::text order by unavailable_on),'[]'::jsonb)
  into dates from public.provider_unavailable_date where provider_id=auth.uid();
 if jsonb_array_length(dates)>512 then raise exception 'Too many dates to verify' using errcode='54000';end if;
 select coalesce(jsonb_agg(d order by d),'[]'::jsonb) into confirmed from (
  select distinct (requested_start_at at time zone 'Asia/Kuala_Lumpur')::date::text d
   from public.booking where provider_id=auth.uid() and current_status in('Accepted','In Progress')
    and requested_end_at>clock_timestamp()) s;
 return r||jsonb_build_object('weekly_state',app_private.provider_weekly_state(auth.uid()),
  'unavailable_dates',dates,'confirmed_dates',confirmed,
  'avatar_path',(select avatar_path from public.provider_profile where provider_id=auth.uid()));
end;$$;
revoke all on function public.my_provider_profile_editor() from public,anon,authenticated,service_role;
grant execute on function public.my_provider_profile_editor() to authenticated;

create function public.save_provider_profile_editor(p_input jsonb,p_expected_revision bigint,p_expected_contact text,
 p_area_ids text[],p_pin_link text,p_weekly_changes jsonb,p_expected_weekly_revision text,
 p_unavailable_dates jsonb,p_expected_unavailable_dates jsonb,p_avatar_path text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); current_dates jsonb; item jsonb; date_value date; expected_dates jsonb;
begin
 perform public.my_provider_weekly_hours();
 if p_expected_weekly_revision is null or
   app_private.provider_weekly_state(actor)->>'revision'<>p_expected_weekly_revision then
  raise exception 'Working hours changed; reload before saving' using errcode='PT409';
 end if;
 if p_unavailable_dates is null or jsonb_typeof(p_unavailable_dates)<>'array'
  or p_expected_unavailable_dates is null or jsonb_typeof(p_expected_unavailable_dates)<>'array'
  or jsonb_array_length(p_unavailable_dates)>512 or jsonb_array_length(p_expected_unavailable_dates)>512 then
  raise exception 'Check unavailable dates' using errcode='22023';end if;
 for item in select value from jsonb_array_elements(p_unavailable_dates||p_expected_unavailable_dates) loop
  if jsonb_typeof(item)<>'string' or (item#>>'{}') !~ '^\d{4}-\d{2}-\d{2}$' then
   raise exception 'Invalid date' using errcode='22023';end if;
  date_value:=(item#>>'{}')::date;
 end loop;
 select coalesce(jsonb_agg(unavailable_on::text order by unavailable_on),'[]'::jsonb)
  into current_dates from public.provider_unavailable_date where provider_id=actor;
 select coalesce(jsonb_agg(v order by v),'[]'::jsonb) into expected_dates
  from jsonb_array_elements_text(p_expected_unavailable_dates) v;
 if current_dates<>expected_dates then
  raise exception 'Unavailable dates changed; reload before saving' using errcode='PT409';end if;
 if (select count(*)<>count(distinct v) from jsonb_array_elements_text(p_unavailable_dates) v) then
  raise exception 'Duplicate unavailable date' using errcode='22023';end if;
 for date_value in select value::date from jsonb_array_elements_text(p_unavailable_dates) loop
  if not (current_dates ? date_value::text) and (date_value<(clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
   or date_value>(clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date+730) then
   raise exception 'Choose a date within the next two years' using errcode='22023';end if;
 end loop;
 if p_avatar_path is not null and p_avatar_path !~ ('^'||actor::text||'/[0-9a-f-]{36}\.jpg$') then
  raise exception 'Choose your own uploaded profile photo' using errcode='42501';end if;
 -- Every nested operation is in this transaction. Any failure rolls back all fields.
 perform public.save_located_provider_profile(p_input,p_expected_revision,p_expected_contact,p_area_ids,p_pin_link);
 if p_weekly_changes is null or jsonb_typeof(p_weekly_changes)<>'array' then
  raise exception 'Check working hours' using errcode='22023';end if;
 if jsonb_array_length(p_weekly_changes)>0 then
  perform public.replace_my_weekly_hours(p_weekly_changes,p_expected_weekly_revision);
 end if;
 delete from public.provider_unavailable_date where provider_id=actor and not (p_unavailable_dates ? unavailable_on::text);
 insert into public.provider_unavailable_date(provider_id,unavailable_on)
  select actor,value::date from jsonb_array_elements_text(p_unavailable_dates)
  where not(current_dates ? value);
 update public.provider_profile set avatar_path=p_avatar_path where provider_id=actor and avatar_path is distinct from p_avatar_path;
 return public.my_provider_profile_editor();
end;$$;
revoke all on function public.save_provider_profile_editor(jsonb,bigint,text,text[],text,jsonb,text,jsonb,jsonb,text)
 from public,anon,authenticated,service_role;
grant execute on function public.save_provider_profile_editor(jsonb,bigint,text,text[],text,jsonb,text,jsonb,jsonb,text) to authenticated;

-- Only profile presentation; never exposes the Provider's private origin/contact.
create function public.provider_avatar_metadata(p_provider_id uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('provider_id',provider_id,'avatar_path',avatar_path,'avatar_color_index',avatar_color_index)
 from public.provider_profile where provider_id=p_provider_id and auth.uid() is not null and (
  provider_id=auth.uid() or (approval_status='approved' and exists(select 1 from public.user_account
   where user_id=auth.uid() and role='owner')));
$$;
revoke all on function public.provider_avatar_metadata(uuid) from public,anon,authenticated,service_role;
grant execute on function public.provider_avatar_metadata(uuid) to authenticated;
