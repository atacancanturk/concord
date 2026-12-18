# 005 • Venue subscription and free buyer participation

Accepted for the initial product · 2026-12-17

The service provider (the venue in the dinner workflow) pays for Concord.
Corporate buyers participate in shared agreements without buying a plan.
The buyer still settles the dinner bill with the venue outside Concord.

The working assumption is that a venue can reuse one workflow across
corporate bookings. [Discovery](../DISCOVERY.md) will test whether that
saves enough staff time for venues to pay. Price, billing cadence, plan
limits and willingness to pay remain open.

### Acceptance examples for phase 7

- A buyer with no paid plan can propose terms, approve revisions and
  dispute a draft when authorized for those actions.
- A paying venue cannot approve on behalf of a buyer or read another
  venue's agreements. Check membership and agreement access independently
  of subscription status.
- If a venue cancels during a dispute, both authorized parties can still
  resolve it. Preserve the accepted revision and service history.

The local demo uses synthetic records and does not bill either party.
