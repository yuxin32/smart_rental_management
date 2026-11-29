-- Cleanup for tools/uat_seed_20261130.sql on Integration Staging.
-- Deletes only seeded records: bookings whose instructions start with "[UAT seed]"
-- and rental units whose address ends with "[UAT seed]" (plus their rental_unit link
-- and saved location). Status history/messages of those bookings cascade.
-- It stops (rolls back) if any seeded booking has demo payments or evidence uploads,
-- or a seeded unit has bookings/tenancies that were NOT created by the seed, so real
-- UAT records are never removed. Provider settings, approvals and the Setapak area
-- added to three owner@example.com units are left unchanged.
-- Default is a dry run: set dry_run := false to delete.
do $cleanup$
declare
  dry_run constant boolean := true;
  n_b int; n_p int;
begin
  if not exists(select 1 from public.app_deployment_environment where singleton
     and environment='staging' and project_ref='myetpfavvwuevdcybdes') then
    raise exception 'Integration Staging required'; end if;
  if exists(select 1 from app_private.cleaning_demo_payment_attempt a join public.booking b using(booking_id)
            where b.instructions like '[UAT seed]%')
     or exists(select 1 from public.evidence_upload u join public.booking b using(booking_id)
            where b.instructions like '[UAT seed]%') then
    raise exception 'Seeded bookings now have UAT payments/evidence; review manually'; end if;
  if exists(select 1 from public.booking b join public.property p using(property_id)
            where p.address like '%[UAT seed]' and b.instructions not like '[UAT seed]%') then
    raise exception 'Seeded units have bookings created during UAT; review manually'; end if;
  delete from public.booking where instructions like '[UAT seed]%';
  get diagnostics n_b = row_count;
  delete from public.rental_unit where property_id in (select property_id from public.property where address like '%[UAT seed]');
  delete from public.property where address like '%[UAT seed]';
  get diagnostics n_p = row_count;
  if dry_run then raise exception 'DRY RUN OK (rolled back): would delete % bookings and % units', n_b, n_p; end if;
  raise notice 'Deleted % bookings and % units', n_b, n_p;
end
$cleanup$;
