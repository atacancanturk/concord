# 3.4 Statement submission and review

Status: verified locally on 2026-12-20. All 21 durable and nine demo checks passed, including Chrome. The recovery manifest matched.

## Contract

An active assigned cashier submits expected version zero with no corrections.
V008 locks the service session and checks the shift again. V003 computes the
total from deliveries, saves the first draft and closes service. Two callers
using the same expected version cannot both publish. After an uncertain result,
read history before retrying. A stale command fails with SQLSTATE 23514.

Only a named buyer representative reviews the current version. DISPUTED and
CORRECTION_REQUESTED require a substantive reason. The cashier submits a batch
of linked replacement totals against that version. Every reference must be
unique, changed, delivered and explained. Publication and all corrections share
one transaction. A failure leaves the previous published version intact.
ACCEPTED is terminal for this workflow. It records a statement decision only.
Settlement remains external. No fiscal document or external message is issued.

DurableAccess.statement returns one published snapshot. All three assigned
roles see original and billed line amounts, the effective correction reason,
delivery exception flags and business status. Review text is visible to buyer
representatives and venue owners. Cashiers see status only for the review.
Unassigned actors see the same empty result as a nonexistent version.
The existing balance query remains a delivery measure. Use the requested
statement version for the corrected amount. This internal durable API is
separate from the disposable HTTP demo.

## Phase 3 acceptance rehearsal

Run ./verify.ps1, ./durable.ps1 -Test and ./backend.ps1 with CONCORD_BROWSER=1.
Fixtures 143 and 144 have 200 attendees and a TRY 500,000 strict ceiling.
Both start with 200 meals at TRY 2,450. A silent buyer leaves an unserved
TRY 53,000 order out of fixture 144. Its first statement is TRY 490,000.
The buyer disputes it, requests another correction on TRY 480,000, then
accepts TRY 485,000. All three versions must survive restore. In fixture 143
the extra was already delivered. Show TRY 543,000 with the exception visible
and TRY 43,000 pending. Fixture 142 races two submissions for version one.

The recovery drill expects 151 agreements, 303 signatures, 154 deliveries,
154 drafts, 20 RLS tables and 103049038 kurus across latest versions.
Restore a pre-upgrade backup into a separate volume with matching code for
rollback. V001 through V007 remain unchanged.

Java checks, ten Python access checks, offline migration assembly and Maven
packaging passed in the working copy. Graphify 3.4 started at 370 desktop
nodes and 909 links. The working copy refreshed to 390 nodes and 998 links.
SQL, configuration and test wiring were inspected separately.
Desktop Graphify 3.4 updated to 388 nodes and 1000 links.
