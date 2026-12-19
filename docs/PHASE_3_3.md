# 3.3 Overrun decisions and notification retries

Status: verified locally on 2026-12-20. All seventeen durable and nine demo checks passed, including Chrome. The recovery manifest matched.

## Durable workflow

V007 preserves V001 through V006. The first over-limit order creates one immutable
request in its transaction. The original receipt is returned on retry. Session
and order identify the cashier shift. The pinned agreement revision supplies
currency, fallback and the named representative. The request captures the old
and projected ceilings and the expected session version. No retrospective
notifications are generated for historical orders.

The buyer inbox is limited to the current named representative. The request UUID
is also the transport idempotency key. Each attempt records a separate result.
The exercise allows three attempts per request. A successful receipt ends retries
without granting consent. Dispatch is explicitly driven by the test harness with
a local callback under the session lock. No real messages are sent. A production
worker must use a lease, external idempotency and reconciliation instead of doing
network I/O inside this transaction.

The decision deadline is the earlier of 15 minutes and service end. A subsequent
order, decision or fulfillment changes the session version. A late, superseded
or post-close response records LATE_REVIEW without reopening service or changing
the limit. No response means no approval. Matching retries return the recorded
outcome. Conflicting responses fail. An approval applies exactly the proposed
ceiling to this session. A separate assigned cashier action checks available
capacity again before delivering an approved held line. The historical held
flag describes the original receipt. Delivery lines determine actual consumption.

The balance uses SpendingPolicy.close on delivered amounts before draft corrections.
REVIEW_EXCESS leaves the excess pending, REVIEW_TOTAL leaves the full amount
pending and REQUIRE_PRIOR_APPROVAL holds unserved items. Denial cannot erase a
reported delivery. Later draft disputes and correction handling belong to 3.4.

## Evidence and rollback

Run ./verify.ps1 and ./durable.ps1 -Test, then ./backend.ps1 with CONCORD_BROWSER=1.
The disposable fixture backdates one deadline with a temporary test trigger,
removed before backup. Check seven requests, one approval, two denials, three
late responses and one unresolved request. Verify concurrent retry deduplication,
receipt recovery, 20 RLS tables and the unchanged latest total of 251325 kurus.
For rollback use the pre-upgrade backup with matching code on a separate volume.

Java 21 checks, ten Python access checks, offline migration assembly and packaging
passed in the working copy. Graphify 3.3 started from the desktop index of 344
nodes and 784 links. The working copy refreshed to 372 nodes and 907 links.
SQL, application configuration and test wiring were inspected separately.
Desktop Graphify 3.3 updated to 370 nodes and 909 links.
