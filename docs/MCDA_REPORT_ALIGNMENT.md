# Provider matching and MCDA report alignment

Checked on 28 November 2026 against Integration Staging
`myetpfavvwuevdcybdes` and source commit `bc82876`. The connected Owner request
flow uses backend eligibility filtering followed by equal-weight MCDA ranking.
The nine calculation checks below passed. They verify calculation behaviour,
not the optimality of the weights or the quality of recommendations to users.

## Report changes to make

Keep the original Objective 1 title, **Integrated Cleaning-Service Booking and
Provider Matching**. Describe availability as a mandatory eligibility condition;
distance, rating and workload are the three weighted criteria. Explain the
change from proposed route distance to implemented geographical distance as an
implementation limitation. Obtain supervisor agreement before treating that
scope difference as an accepted change to the original proposal.

| Report location | Accurate treatment |
| --- | --- |
| Abstract and system overview | Describe a two-stage provider-matching mechanism. Avoid claiming route-based recommendations. |
| Objectives and scope | Retain the booking and provider-selection objective; disclose the distance implementation difference. |
| System design | Explain mandatory filters, normalisation, equal weights and missing-value rules. |
| Implementation | Cite the connected backend RPC and SQL function, rather than the earlier Dart demonstration algorithm. |
| Testing and evaluation | Separate calculation checks, authenticated booking-flow checks and participant feedback. |
| Conclusion | State which matching capabilities were implemented and tested; retain the distance limitation. |
| Future enhancement | Propose road-based travel estimates, evaluation of weights and larger-scale recommendation testing. |

Suggested clarification for Objective 1, subject to the report's approval process:

> To develop an integrated cleaning-service booking and provider-matching
> mechanism that enables Property Owners to request and manage rental-unit-linked
> cleaning services. The system filters providers according to mandatory
> eligibility conditions, including availability, and ranks eligible providers
> using geographical distance, average rating and scheduled workload. Property
> Owners can review the recommendations and select an appropriate provider.

## Report text for system design and implementation

### Eligibility before ranking

The provider-matching mechanism consists of mandatory eligibility filtering and
multi-criteria ranking. A provider must be approved, offer the requested service,
cover the property's service area, and have a matching enabled package for the
selected duration and cleaner count. The requested interval must fit the rental
unit's cleaning window and the provider's weekly working slot. Unavailable dates
and overlapping Accepted or In Progress bookings exclude the provider.
Availability is therefore a mandatory condition: a higher rating cannot
compensate for an unavailable appointment.

The request is checked for an authenticated Owner and an owned rental unit.
The interval must be in the future, remain within one Malaysia calendar day,
and last no more than eight hours. Availability and quote validity are checked
again during the subsequent booking operations. A Pending request does not
reserve the provider's interval; acceptance must still pass conflict validation.

### Criteria and normalisation

Eligible providers are ranked using a weighted-sum MCDA method. The criteria
are geographical distance, average rating and scheduled workload. Each criterion
is assigned a weight of one-third. Shorter distances, higher ratings and lower
workloads receive more favourable scores.

| Criterion | Raw value | Direction |
| --- | --- | --- |
| Distance | Geographical distance rounded to one decimal kilometre | Lower is better |
| Rating | Stored average rating, with null values replaced by 3 | Higher is better |
| Workload | Number of Accepted or In Progress bookings overlapping the seven-day interval beginning at the requested start | Lower is better |

For a criterion value x, minimum m and maximum M among the evaluated candidates:

```text
Benefit suitability = (x - m) / (M - m)
Cost suitability    = 1 - (x - m) / (M - m)
Score               = (distance suitability + rating suitability
                       + workload suitability) / 3
```

Rating uses benefit suitability; distance and workload use cost suitability.
When M equals m, that criterion receives 0.5 for every candidate. A missing
distance receives 0.5; known distance values are normalised using the known
minimum and maximum. A missing rating is replaced by 3 before normalisation,
so its final rating suitability is not necessarily 0.5. The rating default is
a calculation rule and does not constitute a customer review.

The workload interval begins at the requested start timestamp, rather than
midnight on that day. A booking counts when it starts before the interval ends
and ends after the interval begins. Workload measures appointments rather than
hours or individual cleaners. A provider account represents one scheduling
resource; a multi-cleaner package does not permit simultaneous bookings.

Providers are sorted by descending score, then by ascending Provider ID to
resolve ties consistently. The implementation evaluates up to 250 eligible
candidates, initially selected by descending rating with missing ratings last
and Provider ID as the tie-breaker. It returns up to 20 ranked results. The
normalisation is relative to this candidate set, so the score is not a fixed
quality measure or a probability. The current API returns ordered providers,
not the calculated score, and the App does not display a match percentage.
Price is displayed for the Owner's decision but is not a weighted criterion.

### Location and alternative appointment times

Service-area coverage is an eligibility requirement. Geographical distance is
a separate ranking criterion, estimated from the property's and provider's
stored coordinates using a great-circle calculation. It does not represent
road distance, travel time or traffic conditions. Missing coordinates, or an
address change that makes the stored coordinate snapshot outdated, produce no
distance value. Exact provider-origin coordinates are not returned to the Owner
by this matching response; the response contains the rounded distance.

Alternative-time suggestions use a separate procedure rather than the MCDA
score. The search considers the requested calendar date and the following six
dates in Malaysia time, using 30-minute start increments within the applicable
working and property windows. Suggestions preserve the chosen duration and
cleaner count, exclude unavailable dates and conflicting confirmed jobs, and
require service, coverage and package eligibility. Providers already eligible
at the original time are excluded from this alternative list.

Each remaining provider contributes its valid start closest to the original
start, with the earlier start preferred on an equal time difference. Up to
three offers are selected by time difference, rating and Provider ID. The final
returned list is ordered by time difference and Provider ID; rating is not its
final display tie-breaker. Choosing an alternative requires confirmation and a
fresh availability and quote check before submission.

## Worked calculation example

These are synthetic inputs used to check the calculation, not real provider
measurements or participant results. All three candidates are assumed eligible.

| Provider | Distance km | Rating | Active jobs | Distance suitability | Rating suitability | Workload suitability | Score | Rank |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 2 | 4.5 | 1 | 1 | 0.5 | 0.6667 | 0.7222 | 1 |
| B | 8 | 5 | 3 | 0 | 1 | 0 | 0.3333 | 3 |
| C | 5 | 4 | 0 | 0.5 | 0 | 1 | 0.5000 | 2 |

Provider B has the highest rating but does not rank first because distance and
workload also contribute. This illustrates the weighted calculation; it does
not establish that Provider A would be the best choice for every Owner.

## Report text for verification

Nine controlled calculation checks passed using the scoring expression
retrieved from the deployed backend. The expression matched the source
migration after whitespace normalisation. The checks were executed in a
read-only database transaction with synthetic candidate values and no changes
to accounts, appointments or business data.

| Check | Observed result |
| --- | --- |
| Combined criteria | A, C, B; scores 0.7222, 0.5000, 0.3333 |
| Shorter distance | Nearer candidate ranked first |
| Higher rating | Higher-rated candidate ranked first |
| Lower workload | Candidate with fewer active jobs ranked first |
| Identical values and ties | Both scores 0.5; Provider ID ordered the tie |
| Missing distance and rating | Defaults applied; all scores remained defined |
| Single candidate | Returned with score 0.5 |
| All distances missing | Neutral distance treatment; stable ranking |
| No candidates | Empty result |

These checks isolate the ranking expression; they do not execute the entire
eligibility function or demonstrate recommendation effectiveness. Separate
authenticated hosted checks verified Owner request creation, Provider acceptance,
quote preservation, duplicate-request prevention, overlap rejection, role
enforcement and Realtime events, as described in
[CLEANING_PACKAGES.md](CLEANING_PACKAGES.md). Physical two-device UAT and real
participant evaluation must be reported using their own recorded tasks and
responses. Do not turn these nine calculation cases into participant counts or
claim that user feedback proves the weights are optimal.

## Conclusion and limitations for the report

The system implements rental-unit-linked cleaning requests, mandatory provider
eligibility checks and an MCDA ranking mechanism that supports Owner selection.
Controlled checks verified the ranking calculation, while separate hosted
checks verified the request-to-acceptance workflow. The implemented distance
criterion uses geographical estimates rather than the route-distance service
proposed initially. Equal weights provide a baseline configuration and have not
been empirically established as optimal. Candidate limits and missing location
data also constrain how the recommendations should be interpreted.

Future work could incorporate road-based travel estimates, compare alternative
weight settings using recorded user preferences, and evaluate ranking behaviour
with larger candidate populations. A demonstration of distance-based ordering
requires valid property and provider coordinate pins. The current sample
Setapak matching flow has service-area coverage but no such pins, so it does
not demonstrate distance discrimination. One matching provider also cannot
visually demonstrate comparative ranking among several providers.

This matching audit does not establish completion of other proposal commitments,
including cleaning-service payments or background push notifications.

## Implementation references

- [Connected request screen](../lib/owner_provider/screens/connected_booking_request_screen.dart): calls the injected package-matching operation.
- [Workspace actions](../lib/owner_provider/widgets/workspace_actions.dart): supplies the connected package repository operation.
- [Package repository](../lib/owner_provider/services/backend/cleaning_package_repository.dart): `findPackageMatches` calls `find_package_provider_matches`.
- [Migration 053](../supabase/migrations/20261125000053_owner_cleaning_packages.sql): `find_eligible_providers_core`, `find_provider_matches_core` and the package RPC.
- [Migration 050](../supabase/migrations/20261124000050_owner_location_matching_alternatives.sql): `provider_distance` and location checks.

The earlier Dart `ProviderMatchingService` operates on demonstration models.
It uses 1 instead of 0.5 for equal criterion values, begins the workload period
at midnight and uses different tie-breakers. It is not the ranking authority
for the connected package request. Use the backend implementation for report
explanations and code screenshots. This audit leaves both implementations
unchanged.

Private SQL output and calculation receipts remain under ignored `output/`;
they are not required in a teammate's clone. This document contains no login
credentials or server secrets. The official report file and objective wording
have not been overwritten; the passages above are prepared for incorporation
into the appropriate report sections.
