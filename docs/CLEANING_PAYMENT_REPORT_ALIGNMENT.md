# Cleaning payment and completed job value report alignment

## Current accepted scope on 29 November 2026

The user selected a Tenant-style simulated payment workflow rather than Stripe.
See [CLEANING_DEMO_PAYMENTS.md](CLEANING_DEMO_PAYMENTS.md) for the implementation,
database rules, verification and current deployment status. The user has now
confirmed that the supervisor accepts this payment scope. The implemented
payment component can therefore be evaluated as completed within the revised
prototype scope; the absence of Stripe alone no longer makes that revised
payment component incomplete. Real gateway integration belongs under Future
Enhancement, and the final report must clearly describe the payment as simulated.

This is the user's confirmation of the supervisor's acceptance. It applies to
cleaning payments and does not establish approval of other proposal differences.
The official report and original proposal have not been overwritten.

### Current report changes

| Section | Treatment under the accepted scope |
| --- | --- |
| Abstract / overview | Retain cleaning payment initiation and status tracking, explicitly described as simulated. |
| Objective 2 | Describe a simulated post-service payment workflow; evaluate that payment component against the revised scope and its actual verification. |
| Technologies | Flutter and Supabase implement this workflow. Move Stripe from implemented technologies to future gateway integration. |
| Target users, contributions and benefits | Retain Owner confirmation, persistent records and Provider status visibility without claiming actual collection or receipt of funds. |
| Implementation | Explain server-sourced saved amounts, participant-scoped RPCs, demo references, idempotency and immutable terminal results. |
| Testing | Describe simulated success, failure, cancellation, retry, duplicate confirmation, role boundaries and both-role status checks. Do not call these bank or Stripe transaction tests. |
| Conclusion / Future Enhancement | Record completion of the revised prototype payment scope and identify real gateway integration as a future enhancement. |

Suggested explanation of the change:

> The initial proposal planned Stripe-based cleaning-service payments. Following
> supervisor acceptance of a revised prototype scope, the implementation uses a
> simulated payment workflow backed by Supabase. Owners can initiate the workflow
> after service completion, and both booking participants can view its stored
> result. Real payment-gateway integration is reserved for future enhancement.

The following audit records the **pre-change** state on 28 November. Its missing
functionality and conditional approval statements are historical and are
superseded by the current implementation and accepted scope above.

## Historical audit on 28 November 2026

Checked on 28 November 2026 against source commit `bc82876` and Integration
Staging `myetpfavvwuevdcybdes`. The Owner / Provider modules store cleaning
quotes and report the value of completed jobs. They do not currently implement
Owner cleaning-service checkout, verified payment status or Provider settlement.
This is an outstanding part of the original proposal's Objective 2.

## Capabilities and gaps before the accepted change

| Capability | Current implementation | Report treatment |
| --- | --- | --- |
| Provider package price | Server-stored package total with duration, crew and scope | Implemented pricing capability |
| Booking quote | Saved quote snapshot; later package edits do not reprice an existing booking | Implemented quotation capability |
| Provider Earnings | Aggregates saved quotes for Completed bookings by completion date | Completed job value; not confirmed money received |
| Owner Spending | Aggregates that Owner's Completed booking quotes | Completed service value; not a payment statement |
| Owner payment after completion | No connected cleaning checkout or payment attempt operation | Outstanding proposal commitment |
| Cleaning payment status | No linked cleaning payment ledger in the inspected schema | Outstanding proposal commitment |
| Stripe processing | No connected cleaning gateway integration found in the inspected client and function source | Not implemented or demonstrated |
| Platform fee and net payout | Connected records mark settlement data unavailable | Do not present placeholder values as real fees or payouts |

Payment collection and Provider payout are separate capabilities. The proposal
promises cleaning payment initiation and payment-status monitoring; it does
not establish a requirement for an automated marketplace payout system. Do not
expand the missing scope into that additional system without a separate decision.

## What the current reports actually calculate

The Provider `provider_earnings` function restricts results to the signed-in
Provider's bookings whose current status is Completed. The Owner
`owner_spending` function similarly restricts results to the signed-in Owner.
Both use the earliest Completed status-history timestamp as the completion date
and add saved `quoted_amount` values for the selected period.

Last 30 days includes the current Malaysia calendar day and the preceding
29 days, up to the report snapshot time. This month begins on the first day of
the current month in Malaysia time. All time includes dated completions up to
the snapshot. These ranges describe completion dates, not transaction dates.
The list is paginated in pages of up to 20 records; aggregate totals cover the
whole selected range rather than just the visible page.

A completed booking without a saved quote is counted separately as unpriced.
Its missing amount is not represented as a known zero price. A completed booking
without a completion-history timestamp is reported separately as undated and is
excluded from the dated totals. Pending, Accepted, In Progress, Cancelled and
Declined bookings do not contribute to these completed-job totals.

The connected client deliberately marks settlement data unavailable. The
Provider summary says **Completed job value** and **Before fees · not confirmed
paid**. Platform fees and net payouts are unavailable rather than fabricated.
The Owner report also states that completed quote values are not payments or
money received. The section title Earnings does not change these semantics.

For example, completing a booking with a saved RM120 quote adds RM120 of
completed job value to its completion period. It does not establish an Owner
charge, a successful transaction, a platform fee or a RM120 payout to the Provider.

## Why the integrated Tenant payment table does not close this gap

The deployed `payment_transaction` table has mandatory foreign keys to a bill
and an initiating Tenant. It does not link payments to Owner cleaning bookings.
Its existence therefore does not demonstrate cleaning-service payment support.

The inspected `TenantPaymentPage` reads `TenantPreviewData`. Its Confirm Payment
button navigates directly to `TenantPaymentSuccessPage`; that page includes
preview references and values. This inspected page is not evidence of a verified
gateway transaction. This finding concerns that page's implementation and does
not assert that every Tenant billing capability is a preview.

The audit also found no payment-, Stripe-, checkout-, payout- or refund-named
functions in the hosted public / app_private schemas and no payment-named
columns in `booking`. These catalogue checks support the source findings;
function names alone are not a general proof that no external payment system
exists. No gateway execution or real charge was attempted.

## Historical report recommendations before the change

| Report section | Change |
| --- | --- |
| Abstract and overview | Describe quote snapshots and completed-job value reporting; identify cleaning payments as outstanding. |
| Objective 2 evaluation | Record partial achievement: lifecycle, communication, evidence and reporting are implemented, while cleaning payment initiation and status remain outstanding. |
| Technology stack | Distinguish proposed Stripe usage from implemented technologies. Do not list Stripe as an integrated cleaning payment service. |
| Implementation | Explain `quoted_amount`, completion dates and report aggregation. Avoid calling these figures paid revenue, settled earnings or payment history. |
| Testing | Report quotation and report checks separately from gateway tests. A booking acceptance check is not a payment test. |
| Conclusion | Disclose the payment gap when evaluating the original objective. |
| Future enhancement | Include payment integration as an original-scope deferral only if the supervisor accepts that scope change. |

Do not silently remove payment commitments from the original proposal or mark
Objective 2 fully achieved. If scope reduction is accepted, retain a record of
the original commitment, the revised scope and the outstanding functionality.

## Historical implementation wording before the change

The cleaning-service modules maintain a quotation snapshot for each priced
booking, including the agreed session amount and relevant package details.
Provider Earnings and Owner Spending summarise the saved quotation amounts of
completed bookings using their completion dates in Malaysia time. The reports
provide period totals, charts and completed-booking records. Missing prices and
missing completion timestamps are handled explicitly rather than replaced with
invented historical values.

These reports represent completed service value and do not confirm payment
collection or Provider settlement. The current implementation does not connect
Owner cleaning bookings to a payment gateway or maintain verified cleaning
payment states. Platform fees and net payout amounts are therefore shown as
unavailable. Tenant bill-payment structures in the integrated schema serve a
different relationship and do not establish Owner cleaning-payment support.

## Historical objective evaluation before the change

Objective 2 has been partially achieved. The implementation supports booking
lifecycle tracking, participant communication, completion evidence and numerical
service evaluation, together with completed-job value reporting. However, the
proposed ability for Owners to initiate online cleaning-service payments after
completion and monitor verified payment status has not been implemented. The
displayed completed-job totals must therefore be interpreted as saved service
values rather than confirmed payments or settled income.

If the supervisor approves deferring payment integration, the revised scope
should state that decision explicitly. Otherwise, payment initiation and
status monitoring remain implementation work required by the original objective.

## Historical implementation options before the decision

1. **Implement gateway test-mode cleaning payments.** Add a payment operation for
   an eligible Completed booking, a booking-linked payment-attempt record and
   server-verified results. This can demonstrate the promised flow using test
   transactions, without claiming real payment collection or Provider payouts.
2. **Implement a separately agreed manual payment-recording workflow.** Record
   how a payment was reported and who confirmed it. This is a scope change and
   does not fulfil the original Stripe integration commitment by itself. A
   receipt upload or Owner declaration alone must not be described as a
   gateway-verified payment.
3. **Defer cleaning payments with supervisor agreement.** Preserve the existing
   quote and completed-job reports, report partial achievement, and identify the
   payment workflow as deferred original scope rather than a completed feature.

For limited time, option 3 is the smallest implementation change if accepted.
If the original payment commitment must be demonstrated, option 1 addresses
that gap more directly than building a manual substitute. No option is assumed
approved by this audit.

## Minimum acceptance checks if gateway payments are implemented

- Only the booking's Owner can initiate payment for an eligible completed job.
  Completion and payment status remain separate; paying cannot complete a job.
- The server determines the amount from the saved booking quote. The client
  cannot set an arbitrary amount or mark its own payment successful.
- An attempt links to its booking and records its external reference and
  verified outcome. Retries and duplicate result notifications cannot produce
  duplicate successful payment records or charges from a repeated request.
- Success, pending, failure and cancellation are handled explicitly. A success
  screen or return redirect alone does not prove payment; a trusted server-side
  confirmation is required.
- Owner and Provider see the verified payment state for their own booking.
  Completed-job value remains distinguishable from paid totals; test-mode
  transactions remain distinguishable from real money movement.

These are proposed checks, not tests performed in this audit. Gateway-specific
design and configuration must be reviewed before implementation. Refunds,
disputes and automated Provider payouts require their own agreed scope.

## Audit evidence and implementation references

A read-only hosted catalogue query confirmed that the bodies of
`provider_earnings` and `owner_spending` match their source migrations after
whitespace normalisation. It also inspected the Tenant payment foreign keys and
the payment-related catalogue entries described above. It read no individual
payment records and changed no business data. No payment transaction was run.

- [Provider report migration](../supabase/migrations/20261123000033_owner_provider_earnings.sql)
- [Owner report migration](../supabase/migrations/20261123000038_owner_workspace_reports.sql)
- [Quote snapshot migration](../supabase/migrations/20261123000022_owner_booking_quote_snapshot.sql)
- [Tenant bill-payment schema](../supabase/migrations/20261123000001_tenant_initial_schema.sql)
- [Connected earnings repository](../lib/owner_provider/services/backend/supabase_earnings_repository.dart)
- [Connected earnings parser](../lib/owner_provider/services/backend/earnings_snapshot.dart)
- [Provider Earnings screen](../lib/owner_provider/screens/earnings_history_screen.dart)
- [Owner Spending screen](../lib/owner_provider/screens/owner_spend_screen.dart)
- [Inspected Tenant payment page](../lib/features/tenant/presentation/pages/tenant_payment_page.dart)

Private query output and the audit receipt remain in ignored `output/`. This
document contains no credentials, payment references or participant details.
App code, UI, database behaviour and the official report have not been changed.
