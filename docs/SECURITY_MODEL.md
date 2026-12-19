# Security model • Design targets

These are target controls. The demo has temporary synthetic identities, assignment checks, PostgreSQL row policies and an insert-only audit grant. It has no customer accounts, production identity provider, hardened audit service or independently validated privacy controls. See [demo limits](DEMO.md).

## Shared records, separate organizations

The [Phase 2.4 evidence](PHASE_2_4.md) covers internal durable operations,
runtime row policies, revoked access and pooled connection reuse. Public
authentication and the remaining operations are still planned.

Authorize each operation by actor, active membership, assignment, relationship to this resource, action and workflow state. Default to denial. Only an explicit relationship grants access to a shared view. Private notes, unrelated bookings and each party's other partners stay separate. Derive scope from trusted identity and server-side relationships. Recheck it for attachments, exports, jobs, search results, notification links and traces.

| Principal | Normal access | Always excluded by default |
| --- | --- | --- |
| Assigned cashier | Fulfilled lines and submit draft for assigned session | Other sessions, negotiations, buyer files |
| Venue owner | Own proposals, contacts and shared statements | Other venues and buyer-internal deliberations |
| Organizer | Assigned events and attendance confirmation | Commitment changes without delegated authority |
| Buyer representative | Assigned agreement decisions and review requests | Other organizations' records |
| Platform operator | Masked health indicators and opaque IDs | Raw business content and audit history |
| Developer or coding agent | Isolated, synthetic development fixtures | Production identities, backups, secrets and live documents |
| AI worker | Minimum authorized, time-limited document fragment | Direct database writes, approvals, unrestricted search |

Keep a small role assignment feature independent from audit access. Neither party gets an audit dashboard. Each party sees operational facts it needs, such as whether the other accepted the current revision.

## Database and audit

- Apply object checks and row-level security to private and shared tables. Test with the application role. Use separate owners, a non-owner runtime role without bypass privilege and forced row policies where appropriate. Clear transaction context before connection reuse.
- Maintain a separate restricted audit store. A dedicated writer can append. Normal application roles cannot read, update or delete it. Record opaque actor, organization, action, object, revision, decision, timestamp and correlation ID. Never store raw text, identifiers from personal documents, tokens or complete model prompts in logs.
- Restrict reads to approved audit roles. Log reads and exports independently. Use externally anchored integrity checks and protected backups before any pilot. A single database alone cannot prevent a privileged owner from changing it.
- Separate key custody from infrastructure administration. Encrypt sensitive content with independently controlled keys. A database superuser may bypass row policies. A host administrator with code deployment and key access would remain a risk. Separate these powers and validate the threat model before using real data.
- Exceptional access requires a scoped request, reason, independent approval, short expiry, automatic revocation and subsequent review. Never share a general admin credential. Begin with synthetic rehearsals.
- Keep application traces separate from security history. Define retention, deletion and legal access rules during the deferred legal review.

## Phase 1.4 · Disposable PostgreSQL evidence

[FlowTest](../src/test/java/concord/web/FlowTest.java) uses the application
login and the normal pool for concurrent requests. [ConnectionReuseTest](../src/test/java/concord/web/ConnectionReuseTest.java)
uses a separate single-connection pool and verifies the PostgreSQL backend PID.
Only the test launcher installs [fixture helpers](../db/test.sql).
They change synthetic assignments without granting the application general
membership updates. Neither helper is installed by the interactive or smoke demo.

| Scenario | Expected observation |
| --- | --- |
| Booking reassigned while the cashier remains active | The old link and a missing link both return 404. The original cashier retains the other booking. The replacement sees only the reassigned booking. |
| Membership deactivated after service opens | The same code receives empty, non-cacheable 403 responses for reads and orders on both known and missing IDs. The buyer view including notices is unchanged. |
| Connection returned after commit or rollback | The next transaction on the same PostgreSQL backend PID has no actor and sees zero bookings and notices. A different buyer cannot load the original booking or its notice. |
| Final venue acceptance races a mode-only counteroffer | Exactly one write succeeds. Either revision 1 activates unchanged or revision 2 starts inactive with zero approvals. The losing write returns 409. |

The race checks the resulting state whichever request wins. It does not
guarantee both scheduling orders in one run. Revocation is tested after
commit, not during an in-flight write. The demo still has no administrative
reassignment API, durable identity sessions or tenant-specific worker
credentials. Membership rows remain readable by the runtime login and the
simulated delivery function operates across bookings. Before a pilot,
restrict these privileges and test worker isolation, concurrent revocation,
cache boundaries, audit access and session expiry.

## Proof required

Seed 100 fictional venues and overlapping buyers. Exercise allowed access and forbidden cross-venue reads, revoked assignments, old links, worker scope, cache isolation, connection reuse, audit reader restrictions and expired exception access. Check error messages and query result counts for leakage. A denied action must not publish a notification or change service state.

References: [OWASP Authorization](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html), [OWASP Logging](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html) and [PostgreSQL row security](https://www.postgresql.org/docs/current/ddl-rowsecurity.html).
