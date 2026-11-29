# Remove the rental-unit "Permissible cleaning window" (migration 071)

Date: 30 November 2026 (Malaysia). Status: **deployed to Integration Staging on 30 Nov 2026 (~05:10 MYT); phone UAT pending.**

## Decision

Add rental unit records only the unit details. The Owner chooses the date, start
time and package length in **Request cleaning**. The unit no longer carries a fixed
time range that every booking must fit.

Still enforced (unchanged): Provider approval, service type, service area, weekly
working hours, unavailable dates, booking conflicts, package duration, quote and the
Pending response deadline. A request must still **start and finish on the same
Malaysia date**. A time that passes these checks only allows the request to be sent;
it becomes a booking only after the Provider accepts. Acceptance rechecks the latest
database state (hours, days off, confirmed bookings). Work the Provider accepted on
other platforms and never recorded in the app is not visible to these checks.

## Backend — `20261130000071_remove_property_cleaning_window.sql`

Only the window condition is removed from the 070 definitions:

| Function | Before | After |
|---|---|---|
| `app_private.create_pending_booking_core` | `rental_window` outside window | same-day rule only (`same_day_required`) |
| `app_private.find_eligible_providers_core` | empty result outside window | same-day rule only |
| `app_private.find_provider_matches_core` | alternatives clipped to window | alternatives bounded by Provider weekly slot only |
| `app_private.accept_pending_booking` | `rental_window` at acceptance | same-day rule only; hours/days off/conflicts still rechecked |
| `public.revise_pending_booking` | `rental_window` on revision | same-day rule only |
| `public.save_my_property` | window keys required | window keys optional and ignored |
| `lock_property_window_before` trigger | blocked window edits | dropped (with its function) |

`property.cleaning_window_start/end` columns are **kept** (marked deprecated) so no
data is lost, the change is reversible, and installed APKs that still send the keys
keep working.

**Order:** apply 071 **before** installing a build with this change. The new app
omits the window keys, which a pre-071 `save_my_property` rejects.

### Deployment (database maintainer only)

1. Back up Integration Staging.
2. In the SQL Editor run the complete `supabase/deploy/upgrade_remove_cleaning_window.sql`
   once (rebuild with `python tools/build_cleaning_window_removal_upgrade.py`).
   It refuses to run unless the project is Integration Staging, the latest recorded
   migration is 070, 071 is not yet recorded, and all seven affected function bodies
   match the 070 source (md5 of `prosrc`, CRLF normalised to LF because Staging stores
   some bodies with Windows line endings). A read-only check on 30 Nov confirmed all
   seven Staging functions match and the latest recorded migration is 070. A teammate change stops the upgrade
   instead of being overwritten. It also checks booking, history and property data
   are unchanged, then records 071.
3. Do not also run the raw 071 migration; they are two methods for the same change.

The local 066–068 (and 058–062) teammate SQL is still missing from this checkout.
If hosted history is newer than 070, the wrapper stops; compare first.

## App

- Owner Add/Edit rental unit (connected and local demo forms): window section removed.
- Request cleaning: start time selectable across the whole day; the end must fall on
  the same day. Guidance says Provider working hours and availability are checked on
  search. The "duration does not fit your unit's window" block is removed.
- Property details and the local New booking screen no longer show a window.
- Local demo matching/booking store: window exclusion replaced by the same-day rule.
- Messages: new `same_day_required` reason; `rental_window` text kept only for servers
  that have not applied 071.
- About / legal draft wording no longer mentions the property window.

## Verification so far

- Disposable PostgreSQL 16 (local shim, pg_cron stubbed): migrations 001–071 build;
  existing SQL regressions pass (`cleaning_packages` updated: a 06:00 request is now
  rejected as `availability`, i.e. outside the Provider's 08:00–18:00 hours).
- New `supabase/tests/cleaning_window_removal.sql`: before-08:00 match and request,
  after-hours rejection, cross-midnight rejection, 19:00 revision and acceptance,
  property save with/without legacy keys, unknown keys still rejected. It fails
  without 071 and passes with it.
- Wrapper rehearsal: tampered function → refused; clean apply → 071 recorded;
  rerun → refused; regressions pass after the wrapper.
- **Flutter tests not yet run** (no Flutter SDK in the work environment). Run
  `flutter test` in Android Studio. `registered_unit_occupancy.sql` needs seeded
  accounts and was not run (unrelated to this change).

## Staging deployment (30 Nov 2026)

Deployed with `upgrade_remove_cleaning_window.sql` at the user's request. Pre-checks
passed (Staging marker, latest 070, all seven function bodies equal to the 070 source).
Post-checks: latest recorded migration 071; window trigger and lock function removed;
all six replaced function bodies equal the local 071 build; 13 properties and 47
bookings unchanged in count (the wrapper also verified unchanged booking, history and
property data); authenticated EXECUTE grants kept and private cores still not exposed.

Not done: `flutter test` result, two-phone UAT, GitHub push. APK 1.0.3 (71) was built
by the user after this change.
