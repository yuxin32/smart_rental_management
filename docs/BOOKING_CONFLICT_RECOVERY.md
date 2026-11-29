# Booking conflict recovery

Implemented in migration `20261130000070_booking_conflict_recovery.sql` and
deployed to Integration Staging `myetpfavvwuevdcybdes`.

## Flow

1. Existing server acceptance checks stay authoritative. If acceptance returns
   `slot_conflict` or `availability`, the request stays Pending and the Provider
   sees a bottom sheet. No automatic decline or cancellation occurs.
2. **Back to details** preserves Pending. **Decline & notify Owner** explicitly
   records Declined with `Time unavailable`. A persistent detail-page action can
   reopen this choice. Ordinary manual declines use a required reason selector
   with an optional comment; Other requires an explanation.
3. Owner receives the existing participant-scoped in-app booking notification,
   now including the saved reason. A time-unavailable decline has a clear title
   and appears in Needs action. No FCM/background push is added.
4. The notification opens Booking details. Declined Owner details show the reason
   and **Choose another time** / **Find another provider**.
5. These actions open a bottom sheet, retaining unit, service, crew, duration and
   instructions. New-time mode starts without a date/time; other-provider mode
   preserves the former interval if it is still future. The Owner can switch
   between the original Provider and other Providers. No-match results offer
   another date/time and, in original-Provider mode, a direct other-provider search.
6. Existing matching/alternatives and package-creation APIs revalidate availability
   and quote the current price. Owner reviews the quote before submitting a new
   Pending request. The old Declined record is never edited or reopened.

Pending Owner edits continue through the existing Edit request operation. The
property's permissible daily cleaning window was later removed by migration 071;
see [CLEANING_WINDOW_REMOVAL.md](CLEANING_WINDOW_REMOVAL.md).

## Data and permissions

The decline API requires the assigned active Provider, a future Pending booking
and a 3–300 character reason. It uses the established Provider → booking lock
order. A repeated matching decline returns the recorded result without another
history event. Accepted/In Progress/closed or expired requests cannot be declined
through this API. Existing confirmed jobs are never moved or cancelled.

Reasons are returned only through participant-scoped booking/notification RPCs.
Neither the conflicting booking's details nor another Owner's identity is exposed.
Read receipts and notification IDs remain intact. Original booking creation uses
the existing idempotency token on retries; rebooking deliberately creates a new
request and never copies the old quote without checking it.

## Verification

- 514 Flutter checks across Owner/Provider, entry navigation and existing Admin.
- Eight new UI scenarios include both conflict choices, decline reason, closed
  detail actions, retry context/price/token, alternative Provider search, linked
  notification reason, and 320px/200% light/dark modal layouts.
- Two disposable PostgreSQL privilege profiles passed all available migrations,
  profile/avatar, Provider review, conflict recovery and notification-deadline
  regressions. Run `tools/verify_provider_application_review.py` with
  `--extra-test booking_conflict_recovery --extra-test notification_action_deadline`.
- Hosted rollback-only verification passed conflict → decline → Owner notification
  → fresh request; privacy, idempotency and unchanged confirmed-job assertions.
- Guarded deployment verified unchanged booking/history/read-receipt data. No
  existing requests were declined as part of deployment or verification.
- Native-phone UAT is still pending. No APK was generated and GitHub was not pushed.

Build the guarded deploy bundle with `tools/build_booking_conflict_upgrade.py`.
It expects the reviewed hosted 069 baseline; do not bypass a newer team migration.
Team SQL 066–068 must still be merged before a future full CLI database push.
