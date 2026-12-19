# 2.2 - Durable PostgreSQL development profile

Verified locally on Docker on 2026-12-19. Use synthetic
data only. See [2.1](PHASE_2_1.md) for relationships and role boundaries.

## Run from the repository root

Use Windows PowerShell 5.1 or PowerShell 7.2+, JDK 21, Maven and Docker with Linux containers.
The launcher uses the existing local Maven cache and postgres:17-alpine.

| Command | Effect |
| --- | --- |
| `./durable.ps1 -CheckOnly` | Assemble SQL and validate numbering offline. No SQL execution. |
| `./durable.ps1 -Test` | Check migrations, restart, isolation and [backup recovery](PHASE_2_5.md) using synthetic data. Retain a test dump under .build/recovery. |
| `./durable.ps1` | Mount named volume concord-dev-pg17, migrate concord_dev, run the Spring check and keep PostgreSQL available until Enter. Reuse the same volume next time. |
| `./backend.ps1` | Run the original independent disposable demo tests. |

For local inspection while the development launcher waits, use
`docker exec -it concord-dev-pg17 psql -X -U postgres -d concord_dev`
then `TABLE concord.schema_history;`. This is an administrator session.
The random host port binds to loopback. The bootstrap runs over the
container socket. The launcher rotates a temporary runtime password at
startup. The image only uses POSTGRES_PASSWORD to initialize a fresh
volume. Keep Docker access restricted and never mount a production volume.

## Boundary and migration protocol

The durable Spring profile starts a JDBC check without HTTP, demo identity
codes, delivery workers or Hibernate schema generation. The runtime login
can inspect migration history and has [scoped business access](PHASE_2_4.md).
The separate NOLOGIN concord_owner owns the schema. Phase 2.3 added
[revision and service evidence](PHASE_2_3.md).
The demo API still uses its own temporary database.

Append SQL files using the next sequential version under
db/migrations. Use UTF-8 and transaction-safe SQL. Never edit applied
files. The launcher bundles bootstrap and migrations in one psql
transaction with an advisory lock and ON_ERROR_STOP. It compares filenames
and SHA-256 checksums after line-ending normalization. Gaps, changed
history or a newer database abort the run. A failed transaction rolls
back pending changes. After a successful deployment use a corrective
migration or restore a verified backup into a separate volume. Do not
delete the original volume. A retained volume is not a backup.

## Local evidence

JDK 21 Maven offline packaging with tests skipped, verify.ps1 and 12
Python checks passed. Offline assembly rejected a missing V001 and a
standalone COMMIT. An unreachable JDBC endpoint failed at DurableStorage
without starting a web server. Both migration checksums matched across
Windows PowerShell 5.1 and PowerShell 7.6 after the compatibility fix.

The host PowerShell run used Docker because the restricted shell could
not reach the engine. The isolated test applied V001 and V002 on PostgreSQL
17, rejected a duplicate membership, a cross-organization grant, a venue
change and a cross-location shift, and checked runtime isolation. After
restart both migrations were verified without reapplication. The Spring
probe succeeded twice. The test compared the retained relationship IDs
and migration history and checked the organization and shift counts.

The subsequent disposable backend run passed 67 policy checks, revision,
consent and service checks. Surefire reported eight passes, zero errors
and zero failures. The optional browser test was skipped because
CONCORD_BROWSER was unset. This verifies local storage and the existing
demo backend. Durable workflow history and backup restore remain in 2.3
and 2.5 respectively. Hosted CI was not run.

Graphify query: Application. Refresh updated five Java files to 266 nodes
and 540 links. SQL and profile properties were reviewed separately.
Closeout query: DurableStorage. Refresh unchanged at 266 nodes and 540 links.
