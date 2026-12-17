# Product requirements • First bilateral workflow

**Status** — Proposed workflow with a [running synthetic subset](DEMO.md). The two-party choice of overrun policy is confirmed. The three options below are initial interpretations to test.

## Workflow and owners

1. **Buyer organizer** opens a proposal with the venue, service window, planned headcount, currency, spending ceiling, due terms, permitted categories, verification method, decision contact and expiry behavior. A headcount or a quote is planning information. Neither creates a bill.
2. **Venue owner and buyer representative** negotiate in the platform. Either can counter. A counter creates a new immutable revision. Both must accept the same revision before service. A missing overrun rule prevents acceptance. The agreement pins the revision, and later changes require explicit acceptance.
3. **Assigned cashier** opens the session. Verification options include a representative confirming attendance or a pre-agreed invitation method. Start with a representative and an aggregate count. Keep personal attendance data out of the initial slice.
4. **Venue** records each fulfilled order exactly once in integer kuruş. Capture quantity, unit price and order reference. The prototype assumes final prices inclusive of all charges. Amendments use linked corrections with reasons. Never rewrite the accepted revision or drop a delivered item.
5. **Concord** requests a buyer decision immediately on a projected overrun. Show current limit, new amount, excess, affected order and the agreed fallback. Record delivery and failure separately. A delivery receipt proves no consent. The demonstration only returns a proposed action.
6. **Cashier** closes service and submits one versioned invoice draft to the agreed buyer. The statement always shows actual service even while review is open. A buyer may accept, request a correction or dispute, with a reason. The parties see a concise business status, not the security log.
7. **Buyer** settles outside Concord. A later optional confirmation may record the external reference and who supplied it. A sent document, reviewed amount and confirmed payment are distinct facts.

## No-answer policy

| Mode | When the next order crosses the ceiling | If the buyer is silent |
| --- | --- | --- |
| REVIEW_EXCESS | Request review and allow service under this risk allocation | Keep the within-limit amount covered and review the excess |
| REVIEW_TOTAL | Request review and allow service with a visible warning | Hold the full actual amount for review |
| REQUIRE_PRIOR_APPROVAL | Hold the entire triggering order and request approval | Do not serve it. Close on fulfilled amounts. Flag any recorded exception separately |

No automatic approval on timeout. An open request stays unresolved after closing. A denied request never erases service. The assumed handling of an already delivered item under strict mode is to preserve the within-limit portion and flag the excess. Validate this provision in discovery.

A proposed approval grants a specific revised ceiling for this one session. Bind it to a requester, agreement revision, currency, expected session version and expiry. Reject expired decisions and re-evaluate on concurrent changes. A late response after closing goes to the review workflow. An approval should never reopen the service session silently.

## Examples for acceptance

| ID | Situation | Expected result | Coverage today |
| --- | --- | --- | --- |
| C01 | Headcount is 200, actual cost is TRY 490,000, limit is TRY 500,000 | Statement shows TRY 490,000 | Java session and draft |
| C02 | Exactly at limit, then one kuruş over | Normal at equality, excess is one kuruş in excess mode | Java |
| C03 | TRY 543,000 delivered against TRY 500,000 | Review TRY 43,000 or TRY 543,000 per agreed mode | Java |
| C04 | TRY 490,000 delivered plus a proposed TRY 53,000 order, strict mode | Hold proposed order, close at TRY 490,000 unless delivered | Java |
| C05 | A buyer accepts revision 1 while the supplier counters with revision 2 | Revision 2 requires fresh acceptance from both parties | Java and HTTP |
| C06 | The same cashier retries an order | Return the original result once. A different payload with that key conflicts | HTTP |
| C07 | Two orders cross the limit together | Serialize the total and request approval on the correct revision | PostgreSQL race test |
| C08 | An unrelated venue guesses a valid statement ID | Deny without disclosing the document or its existence | Shared booking route |
| C09 | Buyer notification delivery fails | Retain pending review, retry safely and surface delivery status | Simulated transport |
| C10 | A scan and accepted terms disagree | Show evidence to a reviewer, leave accepted terms untouched | Offline conflict detection only |

## Deferred choices

Split billing across multiple buyers, per-person verification, order correction after submission, tax presentation and cross-currency billing need separate decisions. For the first demo use one buyer, one venue, one session, TRY, a single contact and synthetic data.
