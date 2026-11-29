# Cleaning demo payment workflow

The Owner / Provider modules now implement a database-backed **simulated**
payment workflow for completed cleaning bookings. Card, FPX and e-Wallet are
demo choices only. No Stripe account, gateway keys, bank login, card details or
real payment is used. The app shows Demo throughout the payment flow.

## Accepted payment scope

On 29 November 2026, the user confirmed that the supervisor accepts the
simulated payment approach. The agreed payment scope is a prototype workflow:
Owner initiation after completion, server-sourced booking amounts, persistent
simulation results and status visibility for both participants. This payment
component is implemented and verified within that revised scope. Real gateway
integration, including Stripe, is a future enhancement rather than an unfinished
requirement of the revised payment scope.

This confirmation concerns payment scope only. It does not establish acceptance
of unrelated proposal changes or remove the need to report test results and
implementation limits accurately. The original submitted proposal is preserved;
the final report should explain the accepted change.

## Owner and Provider flow

1. Owner opens a Completed booking. The compact Payment card reads the booking's
   saved quote and the latest stored demo result.
2. Pay now opens a bottom sheet. Owner chooses a method and confirms the amount.
   Back closes the sheet without creating any attempt.
3. Confirmation creates or resumes a Pending attempt and records the chosen
   simulated result. The default is Success; Demo options also offers Failure
   and Cancellation for UAT. These are explicitly selected demo outcomes, not
   gateway responses.
4. A successful result displays Paid (Demo), method, DEMO reference and Malaysia
   timestamp. Failed or cancelled attempts can be retried. An interrupted
   confirmation retains Pending and can be resumed or explicitly cancelled.
5. Provider can read the same booking's status and refresh it, but cannot initiate,
   confirm or cancel the Owner's demo payment. The visible card refreshes every
   ten seconds while foregrounded and unpaid, and also refreshes on app resume.
   It does not use payment push notifications.

Only Completed bookings with a positive saved MYR quote can start a demo payment.
The server reads the amount; the app cannot submit its own price. A booking
without a saved price displays that limitation and has no Pay button. Payment
does not edit the booking, complete a job, change its quote or alter its review.

## Database and safeguards

Migration **063**, `20261129000063_owner_cleaning_demo_payments.sql`, adds the
private `cleaning_demo_payment_attempt` table and these authenticated RPCs:

- `cleaning_demo_payment_status(p_booking_id)` permits the booking's Owner and
  assigned Provider to read its current demo state.
- `begin_cleaning_demo_payment(p_booking_id, p_payment_method, p_client_request_id)`
  permits only the owning Owner, after completion, to create or resume an attempt.
- `finish_cleaning_demo_payment(p_attempt_id, p_result)` permits only that Owner
  to resolve an attempt as paid, failed or cancelled **in the simulation**.

The private table has RLS enabled and no direct client table grants. The RPCs
derive the actor from the authenticated session and use booking-level locking.
Only one Pending or Paid attempt can exist per booking. Retry tokens prevent
duplicate attempts after a lost response. Terminal outcomes are immutable:
repeating confirmation does not create a second payment, alter its timestamp,
or change a Paid result into Cancelled. Previous failed/cancelled attempts remain
in the private audit history. Session changes discard client-side results.

All operations require the administrator-owned environment marker to be Staging.
The demo ledger is separate from Tenant `payment_transaction`, real payment
gateways and the Provider Earnings / Owner Spending aggregates. Those aggregates
continue to show completed quote value and do not confirm money received.

## Deployment and verification

### Hosted status on 29 November 2026

Migration 063 is deployed to Integration Staging `myetpfavvwuevdcybdes`; do not
apply it again. A hosted rollback rehearsal passed before deployment. All 46
original bookings, 116 original status-history entries, existing public ACLs,
Tenant payment records and the teammate's 062 migration were preserved.

Authenticated hosted checks exercised failure, retry, cancellation and success,
confirmed matching Owner / Provider reads, rejected Provider writes and anonymous
reads, and verified persistence after a fresh login. A real Flutter widget UI
connected to Staging also pressed Confirm payment in the actual Owner booking
detail and verified the saved result in the actual Provider booking detail.
The final live UI test passed, including connection cleanup. These checks used
existing sample Completed bookings and left explicitly labelled demo records;
they did not change the original booking rows or move any funds.

All **123 focused Flutter regression tests** passed. Static analysis of the
changed screens, repositories and tests reported no errors or warnings;
informational style findings remain. Local PostgreSQL checks passed under both
legacy and disabled default grants, including role boundaries, duplicate tokens,
immutable terminal outcomes and concurrent initiation. These checks do not
replace physical-phone UAT or establish real payment processing.

To try the source, Hot Restart the current integration checkout and open a
Completed booking. Choose one whose Payment card is Unpaid to exercise Pay now;
some sample bookings already display Paid (Demo) from verification. No new APK
was generated, and no source commit or push was performed.

### Source handoff and another environment

This development is on local branch `feature/cleaning-demo-payments`. It has not
been pushed to GitHub. Migration 062 in the shared database belongs to the
teammate's `remove_maintenance_images` change and must be preserved.

For another checkout or environment, inspect existing history first. Do not run
063 again if it is already recorded. The generated SQL Editor deployment file is
`supabase/deploy/upgrade_cleaning_demo_payments.sql`; it requires migration 053,
checks the Integration Staging identity `myetpfavvwuevdcybdes`, records 063 and
runs atomically. The raw migration and generated wrapper are alternative
deployment methods, not two consecutive steps.

Rebuild the wrapper with:

```powershell
python tools/build_cleaning_demo_payments_upgrade.py
```

Local verification uses the existing trusted PostgreSQL binaries and a
disposable loopback database. It creates synthetic Auth / Storage / cron, never
contacts a payment service, and checks both broad legacy and disabled default
grants:

```powershell
python tools/verify_cleaning_demo_payments.py --postgres-bin "PATH_TO_POSTGRES_BIN" --output "PATH_TO_LOCAL_OUTPUT"
flutter test --no-pub test/owner_provider/cleaning_payment_repository_test.dart test/owner_provider/cleaning_payment_card_test.dart
```

## Report wording

The prototype implements a simulated cleaning-payment workflow backed by
Supabase. After cleaning is completed, the Owner can select a demonstration
payment method and record a simulated outcome using the saved booking amount.
Both booking participants can view the stored status, while only the Owner can
perform the simulated payment action. Duplicate requests, interrupted operations
and unauthorised updates are handled through server-side validation and
idempotency controls.

The payment workflow was implemented and tested within the supervisor-accepted
prototype scope. It does not integrate Stripe, verify bank transactions, collect
real funds or settle Provider payouts. Real payment-gateway integration is
identified as a future enhancement. The report should retain this scope
distinction rather than describe simulation records as Stripe transactions.

Suggested revised Objective 2 wording:

> To develop a service-fulfilment and monitoring mechanism that supports
> booking-status tracking, booking-linked communication, before-and-after
> completion evidence, service evaluation, and a simulated post-service payment
> workflow with persistent status records accessible to both booking participants.
