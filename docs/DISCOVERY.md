# Pilot preparation worksheet

No interviews, customer trials, legal decisions or permissions are recorded here. Use fictional bills only. Obtain permission before any outreach.

## 1.2 · Working hypotheses

For the first dinner, can the cashier decide whether to serve an extra order and can both parties explain the resulting draft from the same accepted revision? The organizer and finance reviewer represent one buyer. The cashier acts for the venue.

| Role | Suspected problem | Ask before showing Concord |
| --- | --- | --- |
| Buyer organizer | The person on site may lack authority to raise the ceiling. | Who could authorize the last extra and how did the venue find out? |
| Buyer finance reviewer | Matching a draft to approved terms may require several messages. | How did you reconcile the last difference, and how much active work did that take? |
| Venue owner | Staff may learn which charges are disputed only after service. | When did you first notice the mismatch? Which steps did your booking system already cover? |
| Cashier | Under time pressure, a delivered message may look like permission to serve. | What evidence lets you release a held order? What happens at closing if nobody replies? |

**[Initial subscription model](decisions/005-venue-subscription.md)** · The venue pays for Concord and corporate buyers join for free. Ask the venue owner how often staff reconcile disputed bills, who controls the software budget, who can veto adoption and whether they would fund a subscription. Ask buyer finance what approvals they need to participate for free. Ask both sides separately whether they would schedule another fictional trial. Record role categories and yes/no/unknown only.

If only buyer finance reports repeated work, flag the weak case for venue spending for product review. If neither side reports recurring friction, revisit the problem before adding automation. A second trial alone does not establish willingness to pay.

## Rehearsal

Invite two unrelated buyer–venue pairs separately. Include a cashier, venue owner, corporate organizer and finance reviewer. Ask how they identify the person who can approve an extra order, when they learn about a dispute and what their current booking software handles. Do not collect documents, identities or customer histories.

Give each person the [fictional cards](REHEARSAL.md) one at a time. Keep this answer key separate. Use pair codes A and B. Reverse card order for B. Collect independent answers before discussion. Within each pair use the same facts for every role.

### Facilitator key

All figures are TRY. The cashier follows the accepted rule. Only the authorized buyer can approve an increase during service. At close the venue records actual service and buyer finance reviews the draft. An unanswered request stays unresolved.

| Card | Action when proposed | Served at close | Within commitment | Pending | Closing action |
| --- | --- | ---: | ---: | ---: | --- |
| E | Allow and request review | 543,000 | 500,000 | 43,000 | Review excess |
| T | Allow and request review | 543,000 | 0 | 543,000 | Review full draft |
| H | Hold entire order and request approval | 490,000 | 490,000 | 0 | Exclude unserved order |
| X | Hold entire order and request approval | 543,000 | 500,000 | 43,000 | Flag delivery exception and review excess |

For H, adding even the unused TRY 10,000 to the draft is an error. For X, removing the delivered order hides actual service. Compare with [SpendingPolicyTest](../src/test/java/concord/SpendingPolicyTest.java).

### Manual review baseline

No observations yet. Use the [blank log](review-log.csv) locally under ignored `private/`. Keep one row per pair, role, method and card. Use whole TRY. Leave missing observations blank. Do not enter names or free text.

1. Start with paper and a calculator before any demo. Start timing when the participant sees the full card. Stop at the first complete answer or explicit inability to decide. Include clarification time and count requests. Give no hints.
2. Mark correct only if the service action, decision owner, three amounts and closing action match the key. Count incomplete responses as unsuccessful. Record whether silence was treated as consent separately.
3. For each role and card report median seconds for correct responses alongside correct/attempted, incomplete count and clarification count. With two observations show both times. If none are correct, report time as unavailable. Also count cards per pair where all four roles agree and check that agreement against the key.
4. For a later assisted comparison use the same roles, timing rules and equivalent unfamiliar figures. Compare matched correct attempts using manual seconds minus assisted seconds. Report errors separately. A faster wrong decision is a failure. Keep these task times separate from reported monthly workload.

Plan for 2 pairs × 4 roles × 4 cards = 32 manual attempts. This small exercise identifies wording problems. It cannot establish market demand. Rework disputed wording and repeat before automating it.

## Release gates

| Review | Evidence required before live use | Status |
| --- | --- | --- |
| Product | Agreement on fallback wording, timing, denial and exceptions | Open |
| Commercial | Brand availability, sponsor and operating support | Open |
| Legal and accounting | Expert review of terms, evidence, retention, hosting and fiscal boundaries | Open |
| Security | Independent assessment, revocation, backup restore and incident rehearsal | Open |
| Operations | Named responders, escalation path and tested stop procedure | Open |
| Pilot | Explicit authorization and approved data scope | Open |

If an access failure or fabricated amount appears in rehearsal, stop the affected flow, retain a minimal synthetic counterexample, add a regression test and review before resuming. A payment remains external to Concord.
