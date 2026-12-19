# 2.3 - Commercial history across restarts

[Migration V003](../db/migrations/V003__commercial_history.sql) extends the
[durable development profile](PHASE_2_2.md). Versions 001 and 002 stay
unchanged. This is the storage layer for synthetic data. The disposable
demo still uses its own aggregate. The durable runtime checks the schema
without receiving business data privileges. Phase 2.4 must define and test
scoped access before enabling application reads and writes.

## How history is preserved

| Evidence | Storage rule |
| --- | --- |
| Proposal and counter | Increase the revision number within one agreement. Keep the proposer, timestamp, TRY ceiling in kurus and overrun mode. |
| Acceptance | Store the participant, membership, user, side and timestamp for the exact revision. Reject stale consent, duplicate sides and the same user signing twice. |
| Session | Pin the accepted revision and attendance when service opens. Require both signatures on that revision. |
| Order and delivery | Identify an order by session and reference. A separate delivery row counts it once. A held order is excluded. |
| Statement | Lock the session and calculate each numbered draft from delivered amounts. Close service on initial submission. |
| Review and correction | Keep each buyer verdict. Link each replacement amount and reason to a reviewed draft and a delivered reference. Changes first appear in the next draft. |

All seven history tables reject updates, deletes and truncation. The
original order amount remains available even after correction. Read a
specific submitted version with the following query under the trusted
development owner, binding the two parameters to a session and version.

```sql
SELECT d.version, d.actual_minor, l.reference, l.amount_minor
FROM concord.statement_draft d
LEFT JOIN LATERAL concord.draft_lines(d.session_id, d.version) l ON true
WHERE d.session_id = $1 AND d.version = $2
ORDER BY l.reference;
```

## Restart exercise

Run `./durable.ps1 -Test` in the repository root. The launcher uses an
isolated PostgreSQL 17 volume. It loads [the history fixture](../db/test_history.sql),
checks [expected values](../db/check_history.sql) before and after restart,
and compares the full history snapshot, including actor IDs and timestamps.
The fixture is never loaded by the normal development command.

A buyer accepts revision 1. The provider changes only the overrun mode.
The old approval cannot activate revision 2. Both parties then accept
revision 2. Two meals (800 TRY) and drinks (200 TRY) are delivered. A held
50 TRY item stays out of the draft. The buyer disputes the drink count.
The corrected drinks line is 100 TRY. Draft 1 remains 1,000 TRY and
draft 2 is accepted at 900 TRY.

The test also attempts stale consent, opening with mismatched approvals,
duplicate delivery, delivery of a held item, rewriting a draft, deleting
consent and correcting an accepted statement. Each must fail.

## Boundaries

This migration stores the current proposal fields and actual service
amounts. Additional commercial terms, overrun approval and release of held
items, and user-facing actions follow in Phase 3. No payment is inferred.
Do not retrofit historical consent on pre-existing sessions. If unbacked
non-pending sessions exist, migration must fail for reconciliation. A
failed bundle rolls back. Use a forward corrective migration after success.

## Local evidence - 2026-12-19

The host PowerShell run of `./durable.ps1 -Test` applied V001 through V003
on an isolated PostgreSQL 17 container. After restart the launcher verified
all three checksums and the Spring JDBC probe succeeded again. Both SQL
checks reported two revisions, three signatures (one on revision 1 and
two on revision 2), two deliveries and draft totals of 100000 and 90000
kurus. The full snapshot matched. This exercise uses synthetic SQL fixtures
and removes its test volume at exit.

Maven packaged with Surefire skipped. Separately, `./verify.ps1` passed
67 policy checks and the consent and service suites. All 12 Python checks
passed. Graphify query: Dinner. Refresh reprocessed DurableStorage.java
with topology unchanged at 266 nodes and 540 links. SQL was checked directly.
