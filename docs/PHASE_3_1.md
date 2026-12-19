# 3.1 Durable agreement terms

Status: verified locally on 2026-12-20. Synthetic data only.

## Contract

The existing disposable HTTP demo still exercises the smaller SpendingPolicy aggregate.
The durable profile exposes internal JDBC operations on an already assigned deal.
Trusted provisioning supplies participants. There is no public onboarding endpoint.
An organizer can submit the first proposal. A representative or venue owner can counter.
The named active buyer representative and an assigned owner sign independently.
The transaction supplies the actor and membership. Neither subscription nor a contact
UUID grants access. Only representatives and owners can read the complete revision.

Submit with expected revision 0 for a proposal or the current number for a counter.
V003 serializes the next revision and signatures on the agreement row. A counter
starts without signatures, even for a headcount-only change. Earlier signatures
remain historical. Two signatures freeze negotiation. A replacement after activation
requires a separate agreement.

## Provisional decisions for review

- Use absolute instants at microsecond precision. Validity contains service.
  Both intervals include their start and exclude their end. Sign from valid_from
  until service_end. A future proposal can be recorded before it can be signed.
- STOP_NEW_SERVICE blocks opening and new orders outside service. The end of service
  is the earlier cutoff when validity extends further. Keep prior deliveries,
  closing, review and corrections possible. Never infer consent from expiry.
- Payment is due at a specified instant at or after service end, outside Concord.
  TRY only, integer kurus, nonnegative ceiling, existing three overrun modes.
- Positive planned attendance is independent of verified attendance and charges.
  REPRESENTATIVE and INVITATION record the chosen method. Invitation issuance and
  identity verification are not implemented. No guest list is stored.
- Each new order needs an agreed uppercase category code. The decision contact
  is an active representative on this deal. Recheck at signing and opening.
  No automatic delegation after revocation. Overrun decision delivery is outside 3.1.

## Upgrade and checks

V005 adds a NOT VALID check to preserve existing V001-V004 rows without inventing
terms. PostgreSQL applies the check to every new row. Old incomplete revisions are
excluded from complete terms reads and cannot receive signatures or new service.
Review any live legacy sessions before upgrading. Do not edit history.
For rollback restore the pre-upgrade backup into a separate volume with matching code.

Run ./verify.ps1 and ./durable.ps1 -CheckOnly, then ./durable.ps1 -Test on Docker.
The last command requires a disposable database. It exercises incomplete proposals,
invalid due times, stale signatures, forbidden categories and restart. DurableTermsIT
negotiates tenant fixture 150 before the isolation suite. Recovery must retain both
headcounts, the contact and membership isolation.

## Acceptance evidence

On 2026-12-20 the Java 21 verification script and ten Python access checks passed.
Docker PostgreSQL 17 applied V005 and verified V001 through V005 on replay.
DurableTermsIT (1), DurableIsolationIT (4) and DurableRecoveryIT (3) all passed.
The source and restored manifests matched. The nine-second local rehearsal
preserved 151 agreements, 303 signatures, 152 deliveries, 152 drafts and
251325 kurus across the latest drafts. All 17 tenant tables retained RLS.

The first demo run passed eight checks and skipped the optional browser case.
The browser-enabled rerun passed all nine checks including the Chrome workflow.
Graphify 3.1 refreshed the desktop index from 302 nodes and 659 links to
328 nodes and 731 links. SQL and configuration were checked separately.
