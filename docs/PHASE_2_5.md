# 2.5 - Backup and recovery

Phase 2 exit verified locally on 2026-12-19 with PostgreSQL 17 and
synthetic records. Use PowerShell from the repository root. See the
[launcher prerequisites](PHASE_2_2.md).

## Rehearse with disposable data

Run `./durable.ps1 -Test`. The command uses a unique source volume,
runs the restart and isolation suites, and exercises revocation before
taking the backup. The regular development volume remains separate.

1. Calculate [expected decisions and totals](../db/check_recovery.sql).
   Sum only the latest version per session. Also recalculate every
   historical draft from delivered lines and corrections.
2. Record an ordered [manifest](../db/recovery_manifest.sql) of all 18
   tables, sequence positions, ownership, row policies, runtime column
   grants and function execution privileges while writers are idle.
3. Use pg_dump custom format for the concord schema. Transfer the binary
   archive with Docker copy and compare SHA-256 at source, host and target.
   Retain the dump and its .sha256 sidecar under .build/recovery.
4. Stop the source container. Start a fresh container with separate
   storage. Recreate the [cluster roles](../db/roles.sql) with new
   development credentials. Restore ownership and grants using pg_restore
   in one transaction. Abort on error.
5. Check the manifest before running migrations. Verify the migration
   history and Spring JDBC profile. Exercise [runtime access](../src/test/java/concord/web/DurableRecoveryIT.java)
   using the restored application login. Compare the manifest again after
   the permitted write is rolled back. Dispose of the test containers.

## Back up and reopen local development data

Stop the regular launcher first. Keep an independent copy of any archive
you need before cleaning .build. Use only trusted local synthetic archives.
A checksum detects accidental changes. It cannot authenticate a replaced
archive and sidecar. Archives are unencrypted and excluded from Git.

```powershell
./durable.ps1 -Backup
# Use the exact path printed by the backup command.
./durable.ps1 -Restore '.build/recovery/dev-<id>.dump'
# Use the unique volume name printed after successful verification.
./durable.ps1 -RecoveredVolume 'concord-restore-<id>'
```

A manual restore creates a new persistent volume. It validates the archive,
restores the schema and runs the migration and JDBC checks. The fixture
counts and destructive test lifecycle apply only to -Test. If any check
fails, keep the original volume and archive, inspect the failure and retry
with a new target. Run `./durable.ps1` to return to the original volume.
Never run a restore over the original database.

## Local evidence

The host Docker run passed four isolation and three restored-runtime tests
with zero failures, errors or skips. Both environments contained 151
agreements (150 tenant fixtures plus the original history fixture), 303
signatures, 152 deliveries and 152 drafts. The latest drafts summed to
251,325 kurus (TRY 2,513.25). The original disputed and accepted versions
remained 100,000 and 90,000 kurus. All 17 business tables retained RLS.
The restored login retained authorized access, denied foreign writes,
and preserved revoked memberships, expired venue links and expired shifts.

The recovery stage took 8.2 seconds locally, including container startup,
restore and checks. This measures one small synthetic workload. Production
recovery targets, off-host retention and point-in-time recovery remain
outside this exercise. Manual development-volume modes were not run against
the user's data. Separate checks passed for Java domain behavior, 12 Python
tests and rejection of mismatched digest strings.

Graphify query: DurableAccess. The final refresh processed the new recovery
test and recorded 302 nodes and 659 links. SQL was verified independently.
