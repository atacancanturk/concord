# 2.1 - Organizations and agreement access

Proposed storage contract for [2.2](ROADMAP.md). The disposable demo stays
unchanged. [Decision 005](decisions/005-venue-subscription.md) governs
payment. [Security model](SECURITY_MODEL.md) governs access.

## Who owns what?

A person signs in once and acts through one selected membership at a time.
An organization is a tenant. A venue is a service location owned by one
organization. Buyer and provider are sides of a particular agreement, so
the same company can buy elsewhere without inheriting provider rights.

```mermaid
erDiagram
    USER ||--o{ MEMBERSHIP : holds
    ORGANIZATION ||--o{ MEMBERSHIP : admits
    MEMBERSHIP ||--o{ ROLE_GRANT : receives
    ORGANIZATION ||--o{ VENUE : operates
    ROLE_GRANT ||--o{ VENUE_ASSIGNMENT : scopes
    VENUE ||--o{ VENUE_ASSIGNMENT : limits
    ORGANIZATION ||--o{ AGREEMENT : buys
    ORGANIZATION ||--o{ AGREEMENT : supplies
    VENUE ||--o{ AGREEMENT : hosts
    AGREEMENT ||--o{ PARTICIPANT : delegates
    ROLE_GRANT ||--o{ PARTICIPANT : authorizes
    AGREEMENT ||--o| SERVICE_SESSION : opens
    SERVICE_SESSION ||--o{ CASHIER_SHIFT : staffs
    VENUE_ASSIGNMENT ||--o{ CASHIER_SHIFT : qualifies
```

## Keys and invariants for migrations

Use opaque IDs. Each row below has a primary key id. Require all listed
references unless noted. Retain ended grants and assignments for history.

| Record | Required references and constraints |
| --- | --- |
| organization | Name and lifecycle state. Keep a stable ID across renames. |
| app_user | Unique (issuer, subject), account state. Email is mutable. |
| membership | user_id, org_id, state. At most one active pair. Rejoining creates a new ID. Invitations confer no access. |
| role_grant | membership_id, org_id, role, validity interval. Allow multiple distinct roles per membership. |
| venue | provider_org_id, name, state. Unique (id, provider_org_id). |
| venue_assignment | grant_id, provider_org_id, venue_id, validity. Only venue owners and cashiers. |
| agreement | buyer_org_id, provider_org_id, venue_id, state. Different organizations. Freeze both parties and location at creation. |
| participant | agreement_id, grant_id, org_id, side, validity. Buyer organizer or representative, or provider owner assigned to this venue. |
| service_session | Unique agreement_id, venue_id, state, accepted revision reference at opening. |
| cashier_shift | session_id, venue_assignment_id, venue_id, validity. Cashier role only. |

Enforce matching IDs with composite foreign keys. Carry org_id from
membership through grant and venue assignment. Both agreement and assignment
reference venue(id, provider_org_id). Carry venue_id from agreement through
session and require it on both shift references. For participants, enforce
the side's organization against the agreement and grant, and the owner's
location against the assignment. Use side-specific foreign keys or a
transactional constraint trigger for these conditional checks. No cascading
deletion of agreement evidence. Reference the exact acting membership and
revision on each acceptance. Reject one person accepting both sides of a
revision even through different memberships.

## Authorization contract

Resolve the authenticated user and validate the chosen active membership
on the server. Never combine roles across memberships. Check current grant,
scope, action and workflow state in the same transaction. Recheck before
writes under a consistent lock order with revocation. Use half-open validity
intervals [start, end) and invalidate dependent access when a parent ends.
A replacement receives a new assignment. Old links grant nothing.

| Role | Required scope | Permitted operations within workflow |
| --- | --- | --- |
| Buyer organizer | Buyer membership, then named agreement | Initiate proposal, see assigned logistics, confirm attendance |
| Buyer representative | Buyer membership, then named agreement | Propose, view shared terms, counter, accept for buyer, decide overrun, review or dispute draft |
| Venue owner | Provider membership, venue assignment and named agreement | View shared terms, counter, accept for provider, respond to disputes, delegate a cashier for this venue |
| Cashier | Provider membership, venue assignment and session shift | View service details, open, order, fulfill, submit draft, record linked corrections when allowed |

For creation, validate the buyer grant and eligible destination venue,
then create the agreement and creator participant atomically. Route an
invitation to the designated venue owner. Validate recipient and venue
before binding a participant. A nominated buyer representative also needs
a valid grant and explicit assignment. Invitations alone expose no terms.
Allocate a pending session before assigning a shift. Open only after both
sides accept the same revision and attendance is confirmed.

Deny unlisted actions. No role implies audit, membership administration or
access to private notes of the other side. Organization administrators in
4.2 manage their own memberships separately from agreement access. Scope
lists and object reads alike. Return no record for unrelated IDs. Apply
the same checks to exports and jobs. Set trusted context per transaction,
use a non-owner application role and test PostgreSQL row policies in 2.4.

## Commercial boundary

The provider pays for Concord. Keep plan records separate from grants.
Phase 7 will choose the billing unit and rules for new paid features.
An authorized buyer needs no plan to propose, approve or dispute. Payment
cannot add a participant. Cancellation cannot strand an existing dispute
or erase service evidence. Revocation still removes that person's access.
Dinner settlement remains external.

## Worked example and verification

Acme buys at North and South, two locations of one provider. A North
cashier assigned to dinner A can submit its draft. Even a second dinner
at North requires another shift. Acme's representative assigned to A can
dispute it without paying. Neither gets access to dinner B through Acme.

Run `python scripts/test_phase_2_1.py` with Python 3.12. The executable
examples isolate role and scope decisions with synthetic data and assume
valid workflow state unless specified. They do not exercise PostgreSQL,
HTTP or concurrency. In 2.2 translate the keys into migrations. In 2.3
persist revision evidence. In 2.4 replay the examples against both access
layers, including revoked grants, pooled connections and concurrent changes.

Demo mapping: split `membership.actor` into user and membership, replace
`capability` with grants and replace `booking.buyer/supplier/cashier` with
organization parties, participants and shifts. Keep demo data disposable.
Rollback of this design change requires no database operations.

### 2.1 local evidence

Python 3.12.13 passed all 10 scope examples. Graphify query: Role.
Final refresh unchanged (254 nodes, 522 links). The graph covers src only.
