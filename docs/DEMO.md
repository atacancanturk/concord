# Dinner demo contract

Start with the [Windows walkthrough](../README.md). Each code authenticates a single synthetic identity for one process. HTTP clients send `Authorization: Bearer <temporary-code>` and JSON. Use only loopback. A buyer can propose to one of the seeded venues. The web walkthrough uses buyer1, venue1 and its assigned cashier1. The terminal operator holds all three codes in this development exercise.

## Negotiation

Amounts are non-negative integer kuruş in TRY. Modes are `REVIEW_EXCESS`, `REVIEW_TOTAL` and `REQUIRE_PRIOR_APPROVAL`. The buyer initiates an agreement.

```http
POST /agreements
Content-Type: application/json

{"supplier":"venue1","currency":"TRY","limit":50000000,"mode":"REQUIRE_PRIOR_APPROVAL"}
```

Use the returned id in the following paths. A proposal implies no acceptance. Either negotiating party can counter or accept.

```http
POST /agreements/{id}/revisions/1/acceptances

POST /agreements/{id}/revisions
Content-Type: application/json

{"expected":1,"currency":"TRY","limit":55000000,"mode":"REQUIRE_PRIOR_APPROVAL"}

POST /agreements/{id}/revisions/2/acceptances
```

Repeat the last operation as the other party. A retry from one side yields the same state. An old revision conflicts. Both parties can read their previous revisions with `GET /agreements/{id}`. The assigned cashier sees service information without negotiation history.

## Service and review

All paths below are POST operations relative to `/agreements/{id}`. Use the version and reference returned by the actual order. The effective limit changes for this session alone. The original terms remain intact.

| Path | Actor | Example body |
| --- | --- | --- |
| /attendance | Buyer | `{"count":200}` |
| /session | Cashier | Empty |
| /orders | Cashier | `{"reference":"meal","quantity":200,"unitMinor":245000,"alreadyServed":false}` |
| /orders | Cashier | `{"reference":"extra","quantity":1,"unitMinor":7000000,"alreadyServed":false}` |
| /decisions | Buyer | `{"reference":"extra","revision":2,"version":2,"approve":true}` |
| /orders/extra/fulfillment | Cashier | Empty |
| /drafts | Cashier | Empty |
| /reviews | Buyer | `{"number":1,"verdict":"DISPUTED","reason":"Check the menu price"}` |
| /corrections | Cashier | `{"reference":"meal","replacement":48000000,"reason":"Corrected menu total"}` |
| /drafts | Cashier | Empty |
| /reviews | Buyer | `{"number":2,"verdict":"ACCEPTED","reason":""}` |

The order command records fulfillment immediately when allowed. A strict overrun holds the entire triggering order. Use `alreadyServed=true` only to report delivery that already happened, including exceptions. For a silent buyer skip decision and fulfillment. Closing leaves unresolved requests visible. Late, stale and expired decisions require review and cannot reopen service. A review may also request `CORRECTION_REQUESTED`. Corrections replace the total for a referenced served line and preserve earlier amounts, reasons and drafts.

Invalid input returns 400, missing or invalid identity 401, wrong capability 403, unrelated or absent resource 404, and stale or incompatible state 409. Creation returns 201. A successful order or acceptance returns 200, including a matching retry.

## Limits of this demonstration

Each database contains two synthetic buyers, 100 venues and one assigned cashier per venue. The launcher discards the database on shutdown. One aggregate per agreement is serialized behind a PostgreSQL row lock. Order references are unique per booking with one assigned cashier. Notice delivery deliberately fails once then succeeds locally. A five-second worker checks pending notices. Nothing is sent externally.

The app checks memberships and filters response fields. Row policies limit booking access to named actors. The application sets the actor within the transaction. This trusts the application process. Audit records capture successful commands and retries, with no customer read endpoint. Durable retention, denied-attempt history, independent audit custody, identity lifecycle, multi-user delegation, due terms, scheduling, tax rules, mixed currencies and external integrations remain outside this prototype.

## First review exercise

Predict what happens if the buyer accepts twice and the venue changes the limit. Demonstrate the original acceptance in the history, the empty acceptance set on revision 2 and the stale request conflict. Explain why the revision number is needed even if the two limits happen to match. Then race two TRY 8,000 orders at TRY 490,000 against TRY 500,000. Explain why the final amount is TRY 498,000 and how a retry differs from another order.

For each study week, reserve the last session for a demonstration, one failure, one trade-off and one follow-up exercise. Use [the first seven sessions](LEARNING_PATH.md) for the initial schedule.
