# 004 • Disposable synthetic vertical slice

Implemented for local learning · 2026-12-14

Keep [001](001-application.md) and [002](002-overrun.md). Try one buyer, one venue, one assigned cashier, one session and TRY only. Buyer and supplier decisions belong to immutable terms. Keep historical decisions when a party counters. Freeze negotiation on activation. A later change needs a separate agreement in this prototype.

Use a Java aggregate behind a transactional JPA adapter. PostgreSQL serializes writes per booking and stores the whole small aggregate alongside separate notices and restricted audit events. This favors an inspectable example over high-volume queries. Local HMAC codes stand in for an identity provider. No production trust is attached to them.

An overrun request expires after 15 minutes in this exercise. Approval grants the exact projected ceiling. It does not fulfill a held order. A later order invalidates an older request for direct approval. Review unresolved items at close. Allow linked draft corrections after a dispute or correction request only. These are provisional choices for field validation.

The first local model comparison follows [003](003-inference.md). Neither candidate can write to the backend. Unsupported amounts block promotion. Retain the deterministic baseline for further evaluation. There is no deployment decision.
