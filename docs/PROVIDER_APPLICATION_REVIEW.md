# Provider application review

Implemented in `20261130000069_provider_application_review.sql`.
No APK is built and no existing Provider is approved or returned by this upgrade.

## User flow

- A newly registered Provider verifies email, signs in and can finish Profile,
  service coverage, packages and working hours while approval is pending.
- Inbox shows a clear waiting state with setup links. Original bottom navigation
  and the newer Profile design are retained. Booking reply guidance waits until
  approval; it never points an unapproved Provider at an acceptance button.
- Admin Home → Needs attention → Provider applications. Lists support pending,
  changes requested and approved, with bounded pagination and refresh.
  The Home pending count checks for changes every 30 seconds in the foreground
  and refreshes after returning from the application list.
- Admin opens an application. Email confirmation is checked by the server.
  The four manual checks are business/contact, coverage/starting address,
  services/enabled packages, and working hours that fit a package.
- Approval requires all four manual checks, complete server data and a final
  confirmation. This is application approval, not independent business licensing
  or identity-document verification.
- Request changes requires a 5–1000 character reason. Provider sees the reason,
  edits details and explicitly resubmits. Resubmission returns to pending and
  does not grant access to new work.
- Provider approval status refreshes when its route resumes and every 30 seconds
  while that route is active in the foreground. Inbox also supports pull refresh.
  This is not FCM/background push.

## Server rules

Only an active shared Admin account with an active Admin record can read the
queue/details or make decisions. Provider reads/resubmissions are self-only.
Private audit events record the actor, decision, reason, manual checklist and
reviewed content token. Direct clients cannot edit approval or review fields.

Review uses the same Provider row lock as package/availability edits. The content
token also covers packages, hours, contact, email confirmation and private saved
location. Changed content or an already processed decision returns a conflict.
Existing backend matching/acceptance gates remain authoritative. Existing
approved Providers and confirmed bookings are preserved.

A failed or uncertain write cannot be blindly repeated: the UI requires checking
the saved application before retrying. No account password, role bypass or fake
approval is added.

## Deployment

Hosted Integration Staging: `myetpfavvwuevdcybdes`.
The guarded deploy script requires the reviewed 068 history baseline and 065
profile editor. It verifies original Provider fields and booking rows stay equal
inside the upgrade transaction. Team migrations 066–068 are already hosted billing
changes; this feature does not replay or modify them. Their source must be merged
from the teammate before a future full CLI database push. Never repair or remove
their migration history to bypass a local gap.

`tools/build_provider_application_upgrade.py` builds the guarded SQL; it does not
deploy automatically. `tools/verify_provider_application_review.py` builds two
disposable loopback PostgreSQL databases with differing initial privileges and
runs the full available migration chain, existing profile/avatar regression and
the new rollback-only review/acceptance regression.

## Verification and UAT

- Owner/Provider, entry navigation and existing Admin regression: 505 passed.
- Final focused review checks: 9 passed, including foreground/background count
  refresh and the final approval/resubmission UI.
- New UI checks include approval confirmation/Cancel, required change reason,
  email not confirmed, uncertain writes/reload, explicit Provider resubmission,
  pending Inbox restrictions and 320px/200% light/dark layout.
- Database regression covers roles, incomplete applications, required checklist,
  stale package/hours data, inactive Admin, email confirmation, private records,
  resubmission and blocked-before/allowed-after approval acceptance.
- Physical phone UAT with a newly registered Provider and an Admin is still
  required. Existing approved demo accounts show the normal Inbox, not waiting.
