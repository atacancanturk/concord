# Concord SaaS delivery roadmap

**Planning baseline · 2026-12-17** · 10 phases, 41 subphases, 52 working weeks. The first release serves one corporate buyer and one venue per dinner, in TRY. A company can participate in many separate agreements. Every shared record needs explicit parties and role-specific access.

The [synthetic demo](DEMO.md) already demonstrates bilateral approval, service, disputes, scoped access and a simulated delivery retry. Its database is disposable and its identities are temporary. The [offline model comparison](EVALUATION.md) has not qualified any candidate for business use. All numbered items below are planned work or acceptance checks.

## Operating plan

From **2.1** onward, follow the [Graphify workflow](../AGENTS.md) in every
session. Query the relevant code at the start and refresh the local index
at the end of each subphase. Include the result with the subphase evidence.

Use the [hybrid schedule](LEARNING_PATH.md) of seven two-hour sessions per week. Allocate 72 minutes daily to delivery and 48 to learning, including the weekly review. Over 52 weeks that is about 437 delivery hours and 291 learning hours. External reviews, recruitment and approval delays can extend the calendar.

Start with 1.1. Track each subphase by ID in a focused change with acceptance evidence. Each week demonstrate a working path and one failure. Reforecast every four weeks. Carry unresolved prerequisites forward and move optional features out first. The product owner records scope and release decisions. Engineering supplies tests and rollback evidence. Obtain permission before outreach.

| Phase | Weeks | Subphases | Outcome |
| --- | --- | ---: | --- |
| 1. Product scope and engineering baseline | 1–4 | 4 | Reproducible development workflow |
| 2. Durable multi-tenant storage | 5–8 | 5 | Restorable isolated records |
| 3. Agreement and service integrity | 9–12 | 4 | Repeatable dinner workflow |
| 4. Identity and organization management | 13–18 | 5 | Controlled onboarding and revocation |
| 5. Role-based product experience | 19–22 | 4 | Synthetic customer demonstration |
| 6. Deployment and operations | 23–28 | 4 | Recoverable staging service |
| 7. SaaS plans and subscriptions | 29–34 | 4 | Tested commercial account lifecycle |
| 8. Pilot readiness | 35–40 | 5 | Documented go or no-go decision |
| 9. Restricted pilot | 41–46 | 3 | Evidence of repeat use |
| 10. Limited commercial release | 47–52 | 3 | Launch or defer decision |

## 1. Product scope and engineering baseline

- **1.1** Reproduce the demo from a clean checkout. Inventory prerequisites, run the existing checks and record gaps. Add a regression for changing only the overrun mode at the same ceiling. [Local verification results and setup gaps](PHASE_1_1.md).
- **1.2** [Venue subscription and free buyer participation](decisions/005-venue-subscription.md) accepted for launch planning. [Role hypotheses and manual review protocol](DISCOVERY.md) and [fictional cards](REHEARSAL.md) are ready. Field measurements and willingness to pay remain unverified.
- **1.3** [Review, CI and release checklist](RELEASE.md) prepared. Windows setup and the [1.1 checks](PHASE_1_1.md) passed locally. Verify the first hosted run and enforce branch review on the remote before merging.
- **1.4** [Regression coverage and remaining gaps](SECURITY_MODEL.md) for reassignment, membership revocation, connection reuse and final acceptance racing a mode change.

**Exit** · A clean checkout passes the documented checks. A stale approval cannot activate changed terms. Revoked access fails without leaking another party's data.

## 2. Durable multi-tenant storage

- **2.1** [Organization, membership and agreement access model](PHASE_2_1.md) proposed with [executable access examples](../scripts/test_phase_2_1.py). PostgreSQL enforcement follows in 2.2-2.4.
- **2.2** [Versioned PostgreSQL migrations and isolated durable profile](PHASE_2_2.md) verified locally on Docker on 2026-12-19. Restart, migration replay and disposable demo backend checks passed.
- **2.3** [Commercial history](PHASE_2_3.md) verified on Docker on 2026-12-19. Revisions, signatures, deliveries, draft versions, reviews and linked corrections survived restart and migration replay.
- **2.4** [Tenant isolation](PHASE_2_4.md) verified locally on Docker on 2026-12-19. All four integration tests and revocation checks passed across 100 synthetic venues and 150 agreements.
- **2.5** [Backup and recovery](PHASE_2_5.md) verified locally on 2026-12-19. Restored 151 agreements into a fresh PostgreSQL 17 container. Data, decisions, policies and runtime access checks matched.

**Exit verified for the synthetic workload on 2026-12-19.** After migration, restart and restore, assigned parties retained their records. Unrelated and revoked memberships could not access them.

## 3. Agreement and service integrity

- **3.1** [Durable proposal terms and revision-specific consent](PHASE_3_1.md) verified locally on PostgreSQL 17 on 2026-12-20. All eight durable checks passed and recovery took nine seconds.
- **3.2** [Order integrity](PHASE_3_2.md) verified locally on PostgreSQL 17 on 2026-12-20. Concurrent submissions, retries, held orders and recovery passed.
- **3.3** [Overrun decisions and notification retries](PHASE_3_3.md) verified locally on PostgreSQL 17 on 2026-12-20. All three policies, late decisions, competing retries and recovery passed.
- **3.4** [Statement submission and review](PHASE_3_4.md) verified locally on PostgreSQL 17 on 2026-12-20. Three-role review, competing submissions, both 200-person service scenarios and recovery passed.

**Exit** · Close a synthetic 200-person dinner. Under strict prior approval, TRY 490,000 served plus an unserved TRY 53,000 order closes at TRY 490,000. A delivered exception remains visible. Silence never grants approval.

## 4. Identity and organization management

- **4.1** Replace demo codes outside the demo profile with individual sign-in, recovery and session expiry.
- **4.2** Implement organization creation, invitations, membership changes and removal.
- **4.3** Separate organizer, decision maker, venue owner and assigned cashier permissions. Test switching organizations.
- **4.4** Recheck authority on every request, old link and background job. Revoke sessions and assignments.
- **4.5** Restrict operator access and audit reads. Rehearse exceptional access with expiry and independent approval.

**Exit** · A removed member loses access through an existing session and an old link. An organizer cannot authorize an increase without delegation.

## 5. Role-based product experience

- **5.1** Guide a buyer from workspace setup through the first invitation and proposal.
- **5.2** Show the venue changed terms, outstanding approvals and the accepted revision.
- **5.3** Test mobile cashier entry, duplicate submission, connection loss, accessible controls and dispute feedback.
- **5.4** Rehearse two unrelated fictional buyer–venue pairs with inference disabled. Prepare onboarding material and a demo page describing tested capabilities.

**Exit** · By week 22, target a synthetic demonstration where each role can identify the served total, amount awaiting review and next action without seeing private records. Record confusion and prioritize fixes.

## 6. Deployment and operations

- **6.1** Separate development, staging and production settings, secrets and access. Use synthetic staging data.
- **6.2** Build versioned releases and rehearse deployment, migration failure and rollback.
- **6.3** Monitor latency, failures, notice backlog and resource use with redacted logs. Test alert routing.
- **6.4** Set recovery targets and load expectations. Rehearse outage recovery, restore and tenant resource limits.

**Exit** · Demonstrate recovery within recorded targets and prove a noisy tenant cannot prevent another tenant from closing a dinner under the agreed load.

## 7. SaaS plans and subscriptions

- **7.1** Validate venue willingness to pay, the pricing unit, trial boundaries and plan limits. Record willingness to pay separately from interest.
- **7.2** Enforce venue plan features and usage limits on the server. Test [free buyer participation and access boundaries](decisions/005-venue-subscription.md) without requiring a buyer subscription.
- **7.3** Simulate activation, renewal, upgrade, downgrade, grace period and cancellation with idempotent events.
- **7.4** Verify account closure, export and retention behavior for records shared with another party.

**Exit** · Duplicate renewal events do not double-count usage. A subscription change cannot erase an accepted agreement or block resolution of an existing dispute. Subscription simulations move no money. Venue settlement stays outside Concord.

## 8. Pilot readiness

- **8.1** Obtain product feedback on the three fallback modes and resolve ambiguous wording with both sides.
- **8.2** Obtain expert review of terms, privacy, retention, hosting, accounting and fiscal boundaries.
- **8.3** Arrange independent security review and retest fixes. Include isolation, privileged access, audit integrity and backups.
- **8.4** Assign support and incident owners. Rehearse escalation, customer communication and stopping the service safely.
- **8.5** Record pilot participants, approved data scope, duration, success measures, stop conditions and explicit authorization.

**Exit** · Record evidence for every [release gate](DISCOVERY.md). Any missing approval keeps the environment synthetic. No live pilot starts on a calendar deadline.

## 9. Restricted pilot

- **9.1** Onboard only approved organizations, verify their access and measure the existing process.
- **9.2** Track repeat bookings, time to resolve exceptions, corrections, support effort and incidents.
- **9.3** Compare outcomes against the pre-agreed baseline and resolve release blockers. Stop on cross-party disclosure or incorrect committed totals.

**Exit** · Document whether the pilot met its targets, which users would return and who would pay. If evidence is insufficient, extend only with permission or return to synthetic testing.

## 10. Limited commercial release

- **10.1** Confirm pricing, support commitments, brand, account terms and an approved method for charging the SaaS subscription.
- **10.2** Recheck access, recovery, onboarding and cancellation. Publish only verified capabilities after release approval.
- **10.3** Roll out to a limited cohort after approval. Review retention, recurring revenue, support cost, reliability and rollback triggers before expansion.

**Exit** · Continue only if the commercial owner accepts the evidence and operating responsibilities. Reassess the next cohort after 30 days. Unresolved blockers defer launch.

## Optional document work

During phases 5–8, substitute document experiments for lower-priority enhancements only when discovery shows material review effort. Use the same time budget. ClauseFlow proposes source spans, deterministic code checks currency and arithmetic, and Sentinel checks scope, evidence and cost. Follow the [held-out evaluation plan](EVALUATION.md). No model changes accepted terms. Keep manual workflows available and defer AI if it fails evaluation.

Split billing, additional industries, standalone AI products, banking, custody, direct venue payments and fiscal issuance are outside the first release.
