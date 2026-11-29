# Objective numbering and function mapping

Confirmed working mapping on 29 November 2026. Preserve the order and titles
from the original supplied proposal. This document aligns functions, demo
evidence and future test references; it does not generate the complete Proposal 2,
change the original proposal, or modify App code.

## Canonical order

| Stable ID | Original objective title | Main question answered |
| --- | --- | --- |
| O1 / Objective 1 | Integrated Cleaning-Service Booking and Provider Matching | How does the Owner request cleaning and select a suitable Provider? |
| O2 / Objective 2 | Service-Lifecycle Tracking, Communication, and Completion Evidence | How do the participants carry out, communicate about and review the service? |
| O3 / Objective 3 | Provider Availability and Scheduling Coordination | How does the system validate working time and prevent confirmed booking conflicts? |

Do not swap O2 and O3 to follow the screen navigation order. Demo order may
follow the user journey while each section retains its objective label. If the
final template uses section 1.3 for objectives, map 1.3.1 to O1, 1.3.2 to O2 and
1.3.3 to O3. These are conditional section references, not a claim that the
supplied proposal already contains that numbered heading structure. Elsewhere
use Objective 1/2/3 consistently and keep chapter numbers separate.

## Objective 1 function mapping

| Function ID | Primary function | Owner / Provider entry | Evidence or acceptance condition |
| --- | --- | --- | --- |
| O1-F01 | Rental-unit-linked request information | Owner My Properties / Add rental unit; Request cleaning unit step | Owner selects an owned unit; another Owner's unit cannot be used. Property records support booking rather than constitute tenancy automation. |
| O1-F02 | Provider browsing and profile viewing | Owner Providers and Provider profile | Owner can inspect offered services, pricing information and available profile data. Directory prices alone are not a confirmed booking quote. |
| O1-F03 | Cleaning service, crew and duration selection | Owner Request cleaning | Selected package requirements and the derived appointment end are submitted for server checking. |
| O1-F04 | Eligibility filtering and MCDA ranking | Owner matching results | Mandatory availability and service-area checks run before equal-weight ranking of geographical distance, rating and workload. |
| O1-F05 | Other available time suggestions | Owner matching results / alternative-time confirmation | Suggestions preserve duration and crew, and require confirmation plus a fresh availability/quote check. They are not ranked with the same MCDA score. |
| O1-F06 | Request review, saved quote and Pending creation | Owner request review / booking detail; Provider Inbox receives request | The saved request links unit, service, Provider, time and quote; duplicate submission reuses the request identity. Creating Pending does not reserve capacity. |
| O1-F07 | Booking access and organisation | Owner Bookings / status filters / History | Owner can locate and open their bookings. Actual status transitions are evaluated under O2; time-conflict checks under O3. |

Scope boundaries: geographical distance is not road distance or travel time.
Availability is an eligibility condition, not a fourth weighted score. Price is
not one of the three ranking criteria. Missing-coordinate fallback and candidate
limits are documented in [MCDA_REPORT_ALIGNMENT.md](MCDA_REPORT_ALIGNMENT.md).

## Objective 2 function mapping

| Function ID | Primary function | Owner / Provider entry | Evidence or acceptance condition |
| --- | --- | --- | --- |
| O2-F01 | Provider response and authorised booking lifecycle | Provider Inbox / booking details; Owner booking details | Accept, decline and permitted cancellation actions update authorised states. Pending means awaiting response; acceptance validation also supports O3. |
| O2-F02 | Progress visibility and status history | Both roles' booking details / Status history / booking updates | Participants see saved state and actor/timestamp history. Existing in-app updates do not establish FCM push capability. |
| O2-F03 | Booking-linked communication | Messages / conversation from booking | Only booking participants access the conversation; sending follows the current booking-state rules. Do not promise unrestricted editing or chat in every terminal state. |
| O2-F04 | Before evidence and controlled start | Provider start-cleaning / Before photo flow | Saved Before evidence is required before starting; the service cannot be started early contrary to the permitted start rules. Time validation also supports O3. |
| O2-F05 | After evidence and completion remarks | Provider Complete cleaning; Owner completed-service view | Required After evidence and completion details are saved before completion; Owner can review the service record. |
| O2-F06 | Owner service evaluation | Owner completed booking / review screen | Owner can submit a numerical rating and optional comment for an eligible completed booking. |
| O2-F07 | Simulated post-service payment initiation | Owner Completed booking / Payment / Pay now | Amount comes from the saved quote; Owner selects a demo method and confirms an explicitly simulated outcome. No card or bank details, gateway verification or real charge. |
| O2-F08 | Persistent simulation state for participants | Both roles' Completed booking / Payment | Both participants read the same stored result, reference and time; Provider cannot confirm payment; retry and duplicate confirmation do not create a second successful simulation. |
| O2-F09 | Completed-service value reporting | Provider Earnings; Owner Spending | Reports aggregate completed booking quotes, not money collected or Provider settlement. These support lifecycle reporting without expanding the payment scope. |

Keep the original O2 title for continuity. Its final description should explicitly
include the supervisor-accepted simulated payment workflow and status tracking;
the title need not list every supporting function. Real Stripe processing and
automated Provider payouts must not be presented as implemented. Payment scope
details are in [CLEANING_DEMO_PAYMENTS.md](CLEANING_DEMO_PAYMENTS.md).

## Objective 3 function mapping

| Function ID | Primary function | Owner / Provider entry | Evidence or acceptance condition |
| --- | --- | --- | --- |
| O3-F01 | Provider weekly working time | Provider Services & availability / Working hours | Provider edits daily slots; multiple slots are supported. Confirmed-job protection applies when saving changes. |
| O3-F02 | Exceptional unavailable dates | Provider Services & availability / unavailable dates | Day-off choices exclude unavailable dates without invalidating confirmed appointments. |
| O3-F03 | Owner-selected appointment within the unit window | Owner property cleaning window; Request cleaning date/time | Owner chooses date and time; server checks the complete interval against the permitted daily window. |
| O3-F04 | Provider availability and overlap enforcement | Matching, request submission, Provider acceptance and permitted rescheduling | Server checks working slots, days off and confirmed conflicts at the relevant operation. Pending requests do not reserve the interval; confirmed overlaps are rejected. |
| O3-F05 | Schedule visibility and permitted time changes | My Schedule; authorised rescheduling actions | Calendar/list displays the participant's appointments. Available actions depend on booking state; an In Progress booking cannot be edited as a new request. |
| O3-F06 | Missed response time and start-time boundaries | Pending/expired indicators and Provider booking details | A request past its response deadline is distinguished from actionable Pending; Provider cannot accept an expired interval or start a future job prematurely. Do not claim an Expired database status if the record remains Pending. |
| O3-F07 | Existing Provider local booking reminders | Provider Notifications settings / My Schedule | Accepted appointments synchronised to Android may schedule local reminders with permission. This is supporting functionality, not remote event push or an Owner reminder implementation. |

Scope boundary: no automatic vacant-date generation from tenancies. Owner
chooses the date; current checks use the configured cleaning window and Provider
availability. Tenancy-aware suggestions belong to future enhancement.

## Shared functions and cross references

| Shared area | Primary attribution | Secondary connection |
| --- | --- | --- |
| Availability during matching | O1-F04: suitable-provider selection | O3-F04: scheduling rule that makes the candidate eligible |
| Provider accepts a request | O2-F01: lifecycle transition | O3-F04: acceptance must still pass time/conflict validation |
| Reschedule | O3-F05: appointment time coordination | O2-F02: resulting status/history visibility |
| Before photo and Start job | O2-F04: evidence and fulfilment | O3-F06: permitted start time |
| New request / accepted / completed updates | O2-F02: lifecycle visibility | O1-F06 and O3-F05 supply the underlying request/time context |
| Login, role checks, account-scoped data and error handling | Shared prerequisites across O1-O3 | Not a separate fourth objective and not three independent implementations |
| Profile, theme and Help settings | Supporting usability | Do not replace the three core objectives with page names |

A test may reference a primary and secondary objective, but its outcome should
not be counted twice as two separate user evaluations or independent features.

## Test references and demonstration

Use the task labels below for future UAT/evaluation sheets. They define the
expected task and linkage, not evidence that a participant performed it. Record
actual date, role, participant code, success/failure, assistance and feedback
separately. Do not derive participant counts from automated test cases.

| Task ID | Primary function coverage | Demo / UAT task |
| --- | --- | --- |
| O1-T01 | O1-F01 to F03 | Owner selects their rental unit, service, duration and crew. |
| O1-T02 | O1-F04 to F05 | Owner compares available Providers or confirms a valid alternative time. |
| O1-T03 | O1-F06 to F07 | Owner reviews the saved total, submits once and finds Pending in Bookings; Provider sees it in Inbox. |
| O2-T01 | O2-F01 to F03 | Provider responds; participants inspect the update/history and communicate while permitted. |
| O2-T02 | O2-F04 to F05 | Provider saves Before, starts at an allowed time, then saves After and remarks to complete. |
| O2-T03 | O2-F06 | Owner reviews the completed service and submits a rating. |
| O2-T04 | O2-F07 to F08 | Owner confirms a demo payment; Provider checks the same saved result. Exercise failure/cancellation/retry separately. |
| O3-T01 | O3-F01 to F02 | Provider updates working slots and a valid day off; conflicting confirmed-job changes are rejected. |
| O3-T02 | O3-F03 to F04 | Check a valid interval, an out-of-window interval and a confirmed overlap. |
| O3-T03 | O3-F05 to F07 | Inspect schedule/time changes, expired-request behaviour and future-job start restrictions; check local reminders on Android separately. |

Suggested demo order: O3 working-time setup briefly, O1 Owner request and
matching, O2 Provider response and fulfilment, then an O3 conflict example.
Keep the objective labels fixed even though the live journey crosses them.

Existing automated verification references, without asserting a new run here:

- O1: [Package repository checks](../test/owner_provider/cleaning_package_repository_test.dart),
  [location and alternative-time UI](../test/owner_provider/location_matching_flow_test.dart),
  [package SQL](../supabase/tests/cleaning_packages.sql),
  [location SQL](../supabase/tests/location_matching.sql).
- O2: [Evidence flow checks](../test/owner_provider/connected_booking_evidence_test.dart),
  [evidence checkpoint SQL](../supabase/tests/cleaning_evidence_checkpoints.sql),
  [demo payment UI](../test/owner_provider/cleaning_payment_card_test.dart),
  [demo payment SQL](../supabase/tests/cleaning_demo_payments.sql).
- O3: [Weekly editor checks](../test/owner_provider/provider_weekly_editor_test.dart),
  [schedule checks](../test/owner_provider/schedule_backend_ui_test.dart),
  [start-button checks](../test/owner_provider/scheduled_start_button_test.dart),
  [weekly SQL](../supabase/tests/provider_weekly_hours.sql),
  [response-deadline SQL](../supabase/tests/pending_response_deadline.sql).

These references cover selected functions; they are not a claim that every
listed UAT task, communication scenario or user review has been tested here.
For a code walkthrough use the connected workflow and backend, not a preview
screen with similar names. Keep actual verification receipts separate.

## Application of this mapping

The final Proposal 2, later PPT objective slides and future evaluation-task
tables should use this same O1-O3 order. Existing source files and test names
are unchanged. Historical report-audit notes remain historical; they do not
override this mapping or the accepted payment scope. Complete Proposal 2 will
be assembled only at the user's requested final stage.
