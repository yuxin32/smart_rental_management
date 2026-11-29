# Team handoff — Owner / Provider integration

## Provider profile improvements (29 November 2026)

All four After designs were approved and implemented, preserving the shared
navy theme and existing booking/availability protection rules:

- Starting point uses KL/Selangor building suggestions with search, custom
  locations and separate address details. Coverage remains independently chosen;
  selecting a name never invents coordinates. Current location and manual map
  pins remain available.
- Provider Inbox guidance v2 highlights the first answerable request, or the
  New tab if none exists. Only explicit Next can open the request details;
  the follow-up cue highlights Decline/Accept. The illustration is inert, and
  Skip/background taps never submit a booking action. Existing guide v1 seen
  state does not suppress the updated guide.
- Edit profile expands working hours in place, with per-day editing, time slots,
  Off switches, +more/Show less and unavailable dates. Confirmed-job times and
  dates are protected in the UI and rechecked by the database. These are drafts
  until the fixed Save changes button commits the entire editor transaction.
- Photo/logo selection produces a square 512px JPEG preview, strips source
  metadata, allows removal and retains initials colours as the fallback. Input
  is limited to 5 MB; the private provider-avatars bucket limits output to 1 MB.
  Photos upload only on Save. A failed upload keeps the selection for Retry;
  an uncertain profile write requires checking the saved profile first.
- Saved photos load on the Provider profile and approved Owner-facing Provider
  details. Images use short-lived signed URLs; a failed image load falls back
  to initials. Foreign uploads and deleting a currently referenced photo are
  rejected. Replaced, unreferenced images are cleaned up after confirmed saves.

Migration **20261129000065_provider_profile_editor_media** was applied to
Integration Staging (`myetpfavvwuevdcybdes`). It adds own-editor read/save RPCs,
an optional avatar path and private storage policies; it preserves existing
APIs, records and approval values. The guarded deploy script is
`supabase/deploy/upgrade_provider_profile_editor.sql`; do not rerun a recorded
migration. Hosted booking/history hashes and original profile fields were
unchanged after deployment and the rollback-only editor rehearsal.

The hosted project also acquired migration 066 (`meter_based_billing`) from
separate integration work during this task. It was not changed or deployed by
this profile work. Merge the teammate's migration source before a future CLI
database push; do not repair or overwrite its migration history.

No APK was generated. Two-phone UAT of the approved changes still needs to be
recorded; automated/hosted checks are not participant evaluation results.

## Current-location input (29 November 2026)

- Owner Add/Edit rental unit and the rental-location editor, plus Provider
  location fields, offer **Use my current location**. Permission is requested
  only after pressing the button. The user confirms the reading before the
  pin field changes; the existing form Save persists it through existing RPCs.
- Owner must be at the rental unit. Provider confirms a private service starting
  point. This does not infer a street address or change the chosen service area.
  Cancel, denied permission and failed readings retain the previous pin.
- Uses geolocator 14.1.2, foreground one-shot positioning with a 20-second
  acquisition limit; no background location stream, geocoding service or Maps
  API key. Approximate readings show reported accuracy. Manual pin entry remains.
- Backend distance remains approximate geographic distance between saved pins;
  no road distance, ETA or route-distance ranking has been added. No migration
  is needed for this input improvement.
- Android: run `flutter pub get`, then Stop and Run the app again after the
  native plugin/permission change. Hot reload/restart alone cannot register a
  newly added native plugin. Existing installed APKs remain unchanged.
- Web requires HTTPS or localhost and browser permission. A phone opening a
  plain HTTP LAN address may be unable to use browser geolocation.
- iOS has a When-In-Use purpose string. For future Apple builds with Swift
  Package Manager, use `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios`
  per the plugin instructions; iOS compilation/device verification is pending.
- Real-phone UAT still needs permission allow/deny, Location off, Cancel/Retry,
  Owner pin save and Provider pin save. Automated GPS fixtures do not substitute
  for real-device accuracy/permission checks. Do not mark these UAT tasks passed.

## Get the correct source

Repository: <https://github.com/yuxin32/smart_rental_management>

Use **`integration`** for continued development. The validated combined source
is also merged into **`main`**. The older `integration-owner-provider-latest`
branch is retained as the previous integration checkpoint.

First checkout in PowerShell, from the parent directory where you keep projects:

```powershell
git clone --branch integration --single-branch https://github.com/yuxin32/smart_rental_management.git smart_rental_integration
cd smart_rental_integration
git branch --show-current
git log -1 --oneline
flutter --version
flutter pub get
flutter devices
```

Use Flutter **3.44.2 / Dart 3.12.2**. Open this new folder containing
`pubspec.yaml` in Android Studio, select `lib/main.dart`, then choose the Android
phone or emulator (not Windows desktop). Run from Android Studio, or substitute
the device ID printed by `flutter devices`:

```powershell
flutter run -d YOUR_ANDROID_DEVICE_ID
```

If you already cloned this repository, first run `git status`. Commit your own
changes on your feature branch before switching; do not discard local work.
Then fetch the integration branch and fast-forward it:

```powershell
git fetch origin integration:refs/remotes/origin/integration
git switch integration
git pull --ff-only origin integration
flutter pub get
```

If that local branch does not exist yet, use this instead of `git switch` above:

```powershell
git switch --track origin/integration
```

Compare `git log -1 --oneline` with the handoff commit shared in chat. Start new
work on a separate feature branch based on this integration source:

```powershell
git switch -c feature/your-change
```

Push that feature branch and open a pull request into
`integration` for review, then merge tested changes into `main`.

## Included in this update

- Compact Owner Bookings search / sorting / status and History controls.
- Alternative appointment times with explicit confirmation and a fresh
  server-side availability / quote check.
- Owner cleaning duration and crew selection, with the end time calculated from
  the chosen start and duration.
- Provider cleaning packages with a total session price and included tasks.
- Compact Working hours, editing by day, independent `+more` / collapse and
  protection for confirmed appointments and concurrent edits.
- A shared **`#13213A`** brand primary, based on the approved Tenant / Admin
  heading navy, for both module themes and sign-in role accents. Informational
  accents use the shared navy family; shared success / warning tokens use green
  / orange. Dark-mode foregrounds retain their readable light variants.

Typography changes remain **unapproved and unapplied**: Tenant / Admin retain
Roboto and Owner / Provider retain Inter. The proposed homepage rearrangement
and other preview-only designs are not part of this update. Existing typography,
screen structure, booking rules and semantic booking-status distinctions remain.

The matching audit and report-ready explanation are in
[MCDA_REPORT_ALIGNMENT.md](MCDA_REPORT_ALIGNMENT.md). This distinguishes the
connected backend ranking from the earlier demonstration algorithm, documents
the nine calculation checks and records the geographical-distance limitation.

The separate [cleaning payment audit](CLEANING_PAYMENT_REPORT_ALIGNMENT.md)
distinguishes completed-job quote totals from payment collection. The user later
selected the [database-backed demo payment workflow](CLEANING_DEMO_PAYMENTS.md).
That new development is on local branch `feature/cleaning-demo-payments`, not
yet pushed. Migration 063 adds simulated Owner payment and participant status
tracking; it does not connect Stripe or move funds. Preserve the teammate's 062
maintenance migration. On 29 November 2026, the user confirmed that the supervisor
accepts the simulated payment scope. Evaluate the payment component as a
database-backed prototype and retain real gateway integration as a future
enhancement. This does not establish approval of other scope changes.

## Supabase is a separate step

For the 29 November UAT APK and the deployed 064 notification-action correction,
see [UAT_BUILD_20261129.md](UAT_BUILD_20261129.md). Version 1.0.1 (64) includes
the demo payment workflow and corrected Earnings explanation. Both phones use
one APK; physical two-phone acceptance testing remains to be recorded.

This checkout targets Integration Staging **`myetpfavvwuevdcybdes`**. Do not
redirect it to either original source project's database. A GitHub clone copies
code and migration files; it does not copy hosted users, data, files or deploy
database changes. Use the existing shared Integration backend and arrange
dashboard access through its organization separately if needed.

On 28 November 2026, the missing **053 was deployed and verified on Integration
Staging**, which already had migrations 054–061. See
[CLEANING_PACKAGES.md](CLEANING_PACKAGES.md) for hosted checks, sample packages
and the distinction from physical-phone UAT. For another environment, or before
attempting any upgrade again:

1. In the Integration project's SQL Editor, run the read-only
   `supabase/deploy/verify_cleaning_packages.sql` and inspect the current state.
2. If 053 is missing and 052 is installed, the designated database maintainer
   reviews the upgrade, backs up Integration, then applies the **complete**
   `supabase/deploy/upgrade_cleaning_packages.sql` once.
3. Run the verification SQL again. Do not also run the raw 053 migration after
   the wrapper; they are two deployment methods for the same migration.
4. Provider enables a cleaning service and creates packages with agreed prices
   and scope. Packages are not automatically seeded from hourly rates.
5. Restart the updated app and perform the two-role checks in
   [CLEANING_PACKAGES.md](CLEANING_PACKAGES.md).

If the database is older than 052, follow
[OWNER_PROVIDER_LATEST_UPGRADE.md](OWNER_PROVIDER_LATEST_UPGRADE.md) first. A
normal teammate checkout does not need a new project or database password just
to run the app against the existing configured backend.

## What is intentionally not shared

Local `.env` files, database passwords, server secret keys, private backups,
Android signing keys, build folders and local `output/` captures are excluded.
The client project URL and publishable key are included as app configuration.
Exchange login credentials privately; do not add them to GitHub.

No APK is generated as part of this source handoff. Hosted Auth / Storage,
two-device realtime and physical-device acceptance testing remain separate from
local automated checks.

## Handoff verification

KL / Selangor building suggestions (29 November): Add rental unit retains its
editable Building or tower field and now offers 21 public residential names
alongside the signed-in Owner's saved buildings. Search matches building name,
locality, KL / Kuala Lumpur or Selangor. Selection suggests an existing service
area; it does not create rental inventory, infer ownership, set a room count or
fill an unverified street address. Manual names, blocks and service-area edits
remain available. Existing raw saved building keys take precedence, preserving
the earlier imported-name compatibility behavior. Existing database service
areas were checked read-only; no migration or catalog seeding is required.
Source URLs are retained with every entry in
`lib/owner_provider/content/malaysia_building_catalog.dart` (Platinum Victory,
Mah Sing, Desa ParkCity, Sime Darby Property and Tropicana publications).
The 30 focused Flutter checks cover catalog selection/saving, narrow large-text
suggestions, original property
forms, naming compatibility, matching and Provider coverage layout. No APK was
generated.

Email confirmation follow-up (29 November): signup/resend now request explicit
Android/Web callbacks and return to the existing sign-in form. See
[Email confirmation](EMAIL_CONFIRMATION.md). The scoped hosted allow-list change
was rejected with 403; the integration project's Owner/Administrator must add
the documented three URLs before hosted acceptance testing. No APK was generated.

On 26 November 2026, the updated source passed all 399 Flutter tests. Static
analysis completed without errors or warnings; 433 informational findings
remain. Four local render checks covered role selection, administrator sign-in
and the Owner-facing Provider profile in light / dark appearance. The generated
053 deployment bundle matches its source migration. The earlier local SQL
receipt covers all 53 migrations, seven regression suites and three concurrency
scenarios in four deployment / grant combinations. This handoff did not rerun
or deploy SQL against hosted Supabase.

## Provider approval update (2026-11-30)

Provider waiting/changes-requested Inbox and Profile notices, Admin application
queue/checklist/decisions, Provider resubmission and private audit events are now
implemented. See [PROVIDER_APPLICATION_REVIEW.md](PROVIDER_APPLICATION_REVIEW.md)
for the flow, deployment and UAT notes. Migration 069 is a separate guarded upgrade
after the team's hosted billing migrations 066–068; do not erase their history or
push the full local migration folder before merging those teammate SQL files.
No APK is generated for this update.

## Booking conflict recovery (2026-11-30)

Migration 070 adds reasoned, idempotent Provider decline and participant-only
reason visibility in booking details/notifications. Provider acceptance conflicts
now offer an explicit bottom-sheet decision. Owner can open a compact retry sheet
from Declined details to choose a new time or a different Provider, recheck the
current quote and submit a new request with the original unit/service/duration/
crew/notes retained. See [BOOKING_CONFLICT_RECOVERY.md](BOOKING_CONFLICT_RECOVERY.md).
The permissible property window and all existing acceptance/evidence rules stay
in place. 514 Flutter tests and hosted rollback-only conflict verification passed.
No APK was generated and no existing request was declined by this deployment.
