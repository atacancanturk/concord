# Architecture • Intended boundaries

The diagram is the target design. The [local prototype](DEMO.md) persists one aggregate per booking with JPA, PostgreSQL row locks, named-party policies and separate notice and audit tables. Document evaluation runs independently. Durable deployment, document jobs, exports and real delivery remain future work.

```mermaid
flowchart LR
  Client[API client] --> API[Spring Boot]
  API --> Agreements[Agreement revisions]
  API --> Session[Service sessions and orders]
  API --> Statements[Statements and decisions]
  Agreements --> DB[(PostgreSQL)]
  Session --> DB
  Statements --> DB
  DB --> Outbox[Notification worker]
  API --> Policy[Access policy]
  API --> Audit[(Restricted audit storage)]
  API --> Jobs[Authorized document jobs]
  Jobs --> CF[ClauseFlow / Python]
  CF --> Draft[Reviewable suggestions]
  Draft --> API
  CF --> Sentinel[Redacted trace evaluation]
```

## Narrow first design

See the [2.1 relationship model and authorization matrix](PHASE_2_1.md)
for the proposed identity and agreement boundaries.

Use the Java policy as a pure component. A Spring Boot application service will supply authenticated identity, organization, authority and the accepted terms. The domain computes the outcome. Repositories store the decision and the evidence needed to explain it. A human reviews critical exceptions. A client cannot submit its own covered amount or tenant identity as authority.

| Module | Owns | Boundary |
| --- | --- | --- |
| Identity | Memberships, venue assignments, capabilities | Issues an authorization context |
| Agreements | Proposals, immutable revisions, independent acceptances | Exposes the accepted terms by revision |
| Service | Session, delivered lines, held orders, effective ceiling | Emits order facts and review requests |
| Billing | Immutable statement revisions, dispute reasons | Shares a narrow view with named parties |
| Delivery | Outbox and delivery receipts | No business approval authority |
| Documents | Evidence, extraction drafts and human verification | Cannot commit terms directly |

## First API exercise

Propose a revision, then record one acceptance per side. Candidate routes are POST /agreements, POST /agreements/{id}/revisions and POST /agreements/{id}/revisions/{revision}/acceptances. Authenticate before loading a shared resource. Reject an unrelated actor, a stale revision or a missing policy. Enforce one valid acceptance per party and revision. Use the returned state for an authorized retry. Invalidate previous acceptances on counteroffer. Activate only after both decisions on the current revision.

## Transaction to design next

For an order command, scope its idempotency key to actor organization, session and operation. In one transaction, verify the accepted version, lock the session, compare any existing request fingerprint, evaluate the projected total, record the order status, and append a review event if needed. Held orders contribute zero until fulfillment. Deduplicate notification delivery by event ID and keep the pending amount current. Persist an audit event in the same transaction or use a protected outbox to export it reliably. A remote failure must never undo a recorded delivery of service.

A concurrency test starts with TRY 490,000 and two distinct TRY 8,000 orders under strict mode. With no approval, one may be served and the other must be held. A retry must not create a third order. Test with real PostgreSQL transactions before connecting a notification channel.
