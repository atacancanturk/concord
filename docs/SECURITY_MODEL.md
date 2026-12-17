# Security model • Design targets

These are target controls. The demo has temporary synthetic identities, assignment checks, PostgreSQL row policies and an insert-only audit grant. It has no customer accounts, production identity provider, hardened audit service or independently validated privacy controls. See [demo limits](DEMO.md).

## Shared records, separate organizations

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

## Proof required

Seed 100 fictional venues and overlapping buyers. Exercise allowed access and forbidden cross-venue reads, revoked assignments, old links, worker scope, cache isolation, connection reuse, audit reader restrictions and expired exception access. Check error messages and query result counts for leakage. A denied action must not publish a notification or change service state.

References: [OWASP Authorization](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html), [OWASP Logging](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html) and [PostgreSQL row security](https://www.postgresql.org/docs/current/ddl-rowsecurity.html).
