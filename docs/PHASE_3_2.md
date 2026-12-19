# 3.2 Order integrity

Status: verified locally on 2026-12-20. All ten durable and nine demo checks passed, including Chrome. The recovery manifest matched.

## Durable command

DurableAccess.order accepts a trusted actor, session, Dinner.Item and category.
The runtime role only executes record_order. It cannot insert orders or deliveries
directly. The command resolves an active cashier shift before locking the session
and again after waiting. At READ COMMITTED the next query sees prior deliveries.
Unrelated sessions need different row locks. This avoids a global lock and a
second mutable balance. Summing delivered lines costs one scan per order.

The session and reference identify an order. An identical retry by the same shift
returns the pinned revision, amount, original projection, hold and exception flags,
even after closing. A different payload, shift or legacy row without a receipt
conflicts (23505). Never synthesize a historical projection. A new order on a
closed session fails (23514). Unauthorized sessions fail before lookup (42501).
Exact integer multiplication and addition fail on overflow (22003 in PostgreSQL).
A failed transaction leaves no partial delivery.

As in the demo, a normal order records immediate service. A strict overrun holds
the entire order unless the cashier reports it was already served. Such a report
records an exceptional delivery, never buyer approval. A held reference cannot be
converted by changing its retry payload. Decision delivery and release of a held
order are outside this subphase. Only delivery lines contribute to draft totals.

## Reproduction

Run ./verify.ps1 and ./durable.ps1 -Test. With CONCORD_BROWSER=1 run ./backend.ps1.
The final tenant fixture uses revision 2 with a strict 1000-kurus limit. Two
independent commands for 4 x 250 and 2 x 500 must yield one delivery and one hold,
regardless of order. Racing identical reports for 3 x 50 already served must
produce one exceptional delivery. The draft must equal 1150, never 2150 or 1300.
Check replay after closing and restore. Expect 153 deliveries, 152 drafts and
251325 kurus in latest drafts. No change to V001 through V005.
Restore the pre-upgrade backup into a separate volume with matching code for rollback.

Java checks, Python access checks (10), offline migration assembly and Java 21
packaging passed locally. Graphify 3.2 refreshed the working copy from 328 nodes
and 731 links to 343 nodes and 784 links. SQL and configuration were reviewed separately.
