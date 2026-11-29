# Proposal 2 scope decisions

Updated 29 November 2026. This is a working decision record, not the final
Proposal 2 or a Report. The requested final deliverable is a complete revised
**Proposal 2**, following the supplied proposal structure. Do not convert it into
a final-report structure or overwrite the original proposal during these checks.
Prepare the complete replacement only after the remaining items are resolved.

## Confirmed decisions

### Cleaning payments

The user selected a Tenant-style simulated payment workflow backed by Supabase,
and confirmed that the supervisor accepts that payment scope. The implemented
prototype supports Owner confirmation after completion, stored demo outcomes
and status visibility for both participants. Keep these capabilities in the
final proposal. Describe the simulation explicitly and place real gateway
integration, including Stripe, under future enhancement.

### Notifications and reminders

User decision: **retain the current implementation; adjust the wording together
at the end**. Do not add Firebase or extend reminder functionality as part of
this decision. The existing implementation provides in-app booking updates and
Provider-only Android local reminders for synchronised Accepted appointments.
It does not provide remote new-event push while the App is closed. Changes
made remotely while a phone is offline require a subsequent foreground sync.

For the final Proposal 2, describe those existing capabilities and limitations,
and place Firebase remote push under future enhancement. The confirmation of
supervisor acceptance recorded above relates to payment scope; it is not
independent evidence of approval of other proposal changes.

### State management

Source, dependency manifest and lockfile checked on 29 November 2026. Riverpod
is not installed or imported in the current checkout. Neither the `provider`
package nor Bloc is used. The Owner / Provider modules use Flutter local widget
state, ChangeNotifier-based controllers/bindings and a custom InheritedWidget
for access to shared dependencies. Repositories handle Supabase operations;
account-scoped caches support view refresh and invalidate across session changes.

Decision: **retain the existing App architecture; correct the final Proposal 2
technology description**. No framework migration, UI change, backend migration
or APK is required for this item. A custom class named `AppProviders` is not
Riverpod or the third-party `provider` package.

Suggested technology wording for the final proposal:

> The application uses Flutter and Dart. Local interface state is managed through
> StatefulWidget and setState, while shared state is coordinated through
> ChangeNotifier-based controllers and bindings. A custom InheritedWidget
> provides access to shared dependencies, and repository classes coordinate
> authenticated Supabase operations and account-scoped view caching.

Implementation references:

- [Request form local state](../lib/owner_provider/screens/connected_booking_request_screen.dart)
- [UserSession shared state](../lib/owner_provider/services/user_session.dart)
- [Schedule binding](../lib/owner_provider/services/backend/schedule_binding.dart)
- [Notification binding](../lib/owner_provider/services/backend/notification_binding.dart)
- [AppProviders dependency access](../lib/owner_provider/main.dart)
- [Session snapshot cache](../lib/owner_provider/services/backend/session_snapshot_cache.dart)

### Cleaning windows and tenancy dates

The user selected the recommended minimum-change option on 29 November 2026:
**retain existing code and clarify the final Proposal 2**. This item is resolved
for the current prototype; no new tenancy-to-cleaning scheduling feature is to
be implemented as part of this decision.

The source proposal discusses tenant move-in, move-out and routine cleaning as
use cases. Objective 3 requires validation of an Owner-requested appointment
against Provider availability and active bookings; it does not explicitly
require automatic generation of vacant cleaning dates from tenancy records.
Retain those use cases and the scheduling objective rather than deleting them.

Current behaviour to describe:

- Owner defines the property's permitted daily cleaning window and selects the
  cleaning date, start time and duration.
- The backend validates the selected interval against that window, the requested
  service/package, Provider working slots, days off and confirmed booking
  conflicts. A submitted request remains Pending until Provider acceptance.
- The daily permitted hours are not a tenancy-derived vacant-date calendar.
  The system does not automatically infer vacancy or generate appointments from
  tenancy start/end dates, room vacancies, renewals or early departures.

Suggested Objective 3 wording for the final Proposal 2:

> To develop an availability and scheduling mechanism that enables Property
> Owners to select a cleaning date and time within the rental unit's configured
> cleaning window. The system validates the requested interval against the
> selected Cleaning Service Provider's working availability, unavailable dates
> and existing confirmed bookings. A request remains Pending until the Provider
> accepts it, with availability and overlap validation performed before acceptance.

Future enhancement: optional tenancy-aware cleaning-date suggestions based on
move-in/move-out information, with explicit handling of whole-unit versus room
rental and continued Owner confirmation. Do not describe this extension as an
existing capability or make an occupied unit automatically ineligible for all
routine cleaning.

Implementation references:

- [Owner cleaning-window form](../lib/owner_provider/screens/connected_property_form_screen.dart)
- [Owner property repository](../lib/owner_provider/services/backend/supabase_owner_repository.dart)
- [Owner date/time selection](../lib/owner_provider/screens/connected_booking_request_screen.dart)
- [Backend interval and eligibility rules](../supabase/migrations/20261125000053_owner_cleaning_packages.sql)

### Objective numbering and function alignment

Confirmed on 29 November 2026: keep the original proposal order and titles:

1. **Integrated Cleaning-Service Booking and Provider Matching**.
2. **Service-Lifecycle Tracking, Communication, and Completion Evidence**.
3. **Provider Availability and Scheduling Coordination**.

[OBJECTIVE_FUNCTION_MAPPING.md](OBJECTIVE_FUNCTION_MAPPING.md) is the working
reference for function ownership, cross references, demo entry points and future
UAT task IDs. Simulated payment belongs to Objective 2. Availability is an
Objective 1 eligibility condition supported by Objective 3 scheduling rules;
do not swap the objective order or double-count one implementation. If the
final document uses objective subsections 1.3.1-1.3.3, map them to Objectives
1-3 respectively. The mapping does not generate the full Proposal 2 or modify
the App, original proposal, existing tests or PPT files.

### Flexible scheduling and on-call cleaning

Confirmed by the user on 29 November 2026: retain the existing time rules and
describe the current capability as **Flexible scheduling**, including evening
appointments when the Provider deliberately offers suitable working slots.
Do not label this as 24-hour standby, immediate dispatch or on-call service.

- The Owner's permissible daily cleaning window is an access/scheduling range,
  not the duration of one cleaning job. Do not cap that window at eight hours
  merely because an individual appointment is limited to eight hours.
- Provider working time remains voluntary and independently configured. A
  broad Owner window does not make any Provider available around the clock.
- The complete appointment must fit the Owner window, Provider working slots,
  selected package duration, days off and existing confirmed-job conflicts.
  A request remains Pending until the Provider accepts it.
- Current Standard packages offer 2/3/4 hours; Deep packages offer 4/6/8 hours.
  The existing same-day constraint remains. Do not promise an overnight job
  that crosses midnight.
- Put **On-call / immediate cleaning** under future enhancement. It would need
  explicit opt-in readiness, response/arrival expectations and an urgent-request
  workflow. These features have not been implemented or UAT-verified.

This decision changes scope wording only; it does not authorize a new dispatch
feature, impose daytime-only restrictions or require a new APK.

## Current location versus road distance

On 29 November 2026 the user requested **Use my current location** for the
existing Owner/Provider pin inputs. Coordinates are read on demand, previewed
with accuracy and confirmed locally. They are persisted only by the original
form Save. The area/address fields and existing geographic-distance backend
remain unchanged. This removes the need to copy a Maps link when the user is
at the intended location; it does not implement the original route-distance
commitment or verify that the user is physically at their claimed rental unit.

Confirmed by the user on 29 November 2026: put **road-distance integration,
route-based provider ranking and estimated driving time** under **Future
Enhancement**. Do not add a routing API in the current implementation scope.
Keep the current-location input and existing approximate geographic-distance
calculation for the current version and UAT.

When consolidating the final Proposal 2, describe the current distance criterion
as approximate geographic distance and disclose the change from the original
route-distance proposal. Do not claim road distance, traffic-aware travel time
or navigation is implemented. This is a user-confirmed scope decision;
supervisor acceptance of this particular adjustment has not been established.

Reference: Google's Routes API setup requires an enabled project/API and a
restricted credential; normal use requires billing. Its limited Demo Key
option supports computeRoutes, not computeRouteMatrix:
<https://developers.google.com/maps/documentation/routes/get-api-key>.

This working note is not the final Proposal 2; do not rewrite the original
proposal or fabricate UAT results.

## Remaining sequence from the user's checklist

Objective numbering and function alignment is complete. The next item is
evaluation evidence, to be organised using the user's actual task records and
feedback. Preserve
verified package API and MCDA findings when assembling the final Proposal 2.
Do not invent participant numbers, feedback results, supervisor decisions or
road-distance integration. The original proposal and formal deliverable remain
unchanged until the agreed final consolidation.
