# 2.4 - Tenant isolation

Verified on 2026-12-19 in the local Docker test volume. Run
`./durable.ps1 -Test` with Docker Desktop and PowerShell. The script
replays migrations and checks commercial history across a restart before
loading [synthetic tenants](../db/test_tenants.sql). Only the temporary
test volume receives these fixtures.

## Access boundary

[DurableAccess](../src/main/java/concord/web/DurableAccess.java) starts
a transaction per operation and sets the user and selected membership
locally. It checks the requested action against current assignments.
The database [V004 migration](../db/migrations/V004__tenant_scope.sql)
enables row security on 17 tables and restricts columns and commands.
The runtime login has no owner or bypass privileges. An absent context
returns no business rows. The non-login owner resolves private grants
through actor_scope. The service guard takes the session lock with owner
rights only after the review authorization trigger checks the target.

| Operation | Allowed scope |
| --- | --- |
| List agreements | Assigned buyer organizers, representatives and venue owners |
| Read draft amounts | Assigned representatives, owners and cashiers on the specific shift |
| Submit a draft verdict | Assigned buyer representative for that agreement and session |
| Read raw memberships or signer user IDs | No runtime grant |
| Update agreement state directly | No runtime grant |

Both Java and PostgreSQL use the same membership resolver. The tests also
issue SQL without the Java service filters. The application must authenticate
the user before constructing an Actor. The database trusts transaction
settings supplied by the backend. Do not expose the database login, allow
arbitrary SQL, or accept user IDs as proof of identity. The durable profile
has no public HTTP sign-in. Production authentication belongs to Phase 4.
These tests cover sequential revocation, not races with an in-flight write.

## Evidence

[DurableIsolationIT](../src/test/java/concord/web/DurableIsolationIT.java)
ran under the actual runtime login with a one-connection pool. Four tests
passed, with zero errors, failures or skips.

- One user selected two memberships with disjoint sets of 100 and 50
  agreements. The second buyer shared 50 venues with the first. Each of
  100 venue owners saw exactly their expected agreement IDs.
- A buyer dispute persisted and was visible to the correct owner. Another
  membership, the owner and a cashier could not submit it on the buyer's
  behalf. Direct unauthorized inserts returned SQLSTATE 42501.
- Unfiltered SQL returned only assigned records. Private identity columns
  and direct agreement updates were denied.
- The same PostgreSQL backend PID had no remaining actor, membership or
  visible drafts after both commit and rollback.

[Revocation checks](../db/check_revocation.sql) removed buyer access to reads
and writes while preserving the other membership. Expiring one cashier shift
preserved the other session. Expiring the owner assignment removed access.
All four migrations were verified after restart. History comparison passed.
Separately, the Java domain checks and 12 Python checks passed.

Graphify queries: DurableStorage and DurableAccess in 2.4.
The 2.4 refresh updated three Java files to 292 nodes and 620 links.
SQL was inspected and exercised separately. For rollback, stop durable
access and use a forward migration or an isolated verified backup. Do
not disable policies while retaining runtime grants.
