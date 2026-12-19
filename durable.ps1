[CmdletBinding(DefaultParameterSetName='Dev')]
param(
    [Parameter(ParameterSetName='Test')][switch]$Test,
    [Parameter(ParameterSetName='Check')][switch]$CheckOnly,
    [Parameter(ParameterSetName='Backup')][switch]$Backup,
    [Parameter(ParameterSetName='Dev')][Parameter(ParameterSetName='Backup')]
    [ValidatePattern('^concord-restore-[0-9a-f]{32}$')][string]$RecoveredVolume,
    [Parameter(ParameterSetName='Restore')][string]$Restore
)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
$old = @{}
foreach ($key in 'JAVA_HOME','POSTGRES_PASSWORD','CONCORD_DB_PASSWORD','CONCORD_DB_URL') {
    $old[$key] = [Environment]::GetEnvironmentVariable($key)
}
$container = $testVolume = $null
function Invoke-ConcordSql([string]$Sql) {
    $Sql | docker exec -i -e CONCORD_DB_PASSWORD $container psql -X -q -1 -v ON_ERROR_STOP=1 -U postgres -d concord_dev -f -
    if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL transaction failed' }
}
function Get-ConcordTestSnapshot {
    # Compare the actual keys, relationships and migration timestamps across restart.
    $query = @'
SELECT jsonb_build_object(
    'revisions', (SELECT jsonb_agg(r ORDER BY revision) FROM concord.agreement_revision r),
    'signatures', (SELECT jsonb_agg(a ORDER BY revision, side) FROM concord.revision_acceptance a),
    'sessions', (SELECT jsonb_agg(s ORDER BY id) FROM concord.service_session s),
    'orders', (SELECT jsonb_agg(o ORDER BY reference) FROM concord.service_order o),
    'deliveries', (SELECT jsonb_agg(d ORDER BY reference) FROM concord.delivery_line d),
    'drafts', (SELECT jsonb_agg(d ORDER BY version) FROM concord.statement_draft d),
    'reviews', (SELECT jsonb_agg(r ORDER BY version) FROM concord.draft_review r),
    'corrections', (SELECT jsonb_agg(c ORDER BY change_no) FROM concord.line_correction c),
    'history', (SELECT jsonb_agg(h ORDER BY version) FROM concord.schema_history h),
    'records', (SELECT jsonb_agg(to_jsonb(r) ORDER BY r.shift_id)
                FROM (SELECT s.id AS shift_id, s.session_id, s.venue_assignment_id,
                             a.id AS agreement_id, a.buyer_org_id, a.provider_org_id,
                             a.venue_id, g.membership_id, m.user_id
                      FROM concord.cashier_shift s
                      JOIN concord.service_session d ON d.id = s.session_id
                      JOIN concord.agreement a ON a.id = d.agreement_id
                      JOIN concord.venue_assignment v ON v.id = s.venue_assignment_id
                      JOIN concord.role_grant g ON g.id = v.grant_id
                      JOIN concord.membership m ON m.id = g.membership_id) r)
);
'@
    $snapshot = $query | docker exec -i $container psql -X -At -v ON_ERROR_STOP=1 -U postgres -d concord_dev
    if ($LASTEXITCODE -ne 0 -or !$snapshot) { throw 'Cannot read restart snapshot' }
    $data = $snapshot | ConvertFrom-Json
    if ($data.records.Count -ne 1 -or $data.history.Count -lt 8) { throw 'Incomplete restart snapshot' }
    return $snapshot
}
function Wait-ConcordPostgres {
    for ($i=0; $i -lt 60; $i++) {
        docker exec $container pg_isready -q -h 127.0.0.1 -U postgres -d concord_dev
        if ($LASTEXITCODE -eq 0) { break }
        Start-Sleep -Milliseconds 500
    }
    if ($i -eq 60) { throw 'PostgreSQL startup timed out' }
    $binding = docker port $container 5432/tcp
    if ($binding -notmatch '^127\.0\.0\.1:(\d+)$') { throw 'Unexpected database binding' }
    $env:CONCORD_DB_URL = "jdbc:postgresql://127.0.0.1:$($Matches[1])/concord_dev"
}
function Start-ConcordStorageCheck {
    Wait-ConcordPostgres
    Invoke-ConcordSql $sql
    & "$env:JAVA_HOME/bin/java" -jar target/concord-0.1.0-SNAPSHOT.jar --spring.profiles.active=durable
    if ($LASTEXITCODE -ne 0) { throw 'Durable profile failed' }
}
try {
    . ./scripts/migrations.ps1
    . ./scripts/recovery.ps1
    $sql = (Get-ConcordMigrationSql) -join "`n"
    if ($CheckOnly) { Test-ConcordArchiveGuard; Write-Host 'Migration bundle and archive guard checked offline.'; return }
    docker info --format '{{.ServerVersion}}' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop with Linux containers must be accessible.' }
    . ./jdk.ps1
    $env:JAVA_HOME = Get-ConcordJdk
    $maven = if ($IsLinux) { 'mvn' } elseif (Test-Path .build/tools/apache-maven-3.9.11/bin/mvn.cmd) {
        '.build/tools/apache-maven-3.9.11/bin/mvn.cmd'
    } elseif (Test-Path .build/apache-maven-3.9.11/bin/mvn.cmd) {
        '.build/apache-maven-3.9.11/bin/mvn.cmd'
    } else { 'mvn.cmd' }
    & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp package -DskipTests
    if ($LASTEXITCODE -ne 0) { throw 'Packaging failed' }
    if ($PSCmdlet.ParameterSetName -eq 'Restore') {
        Restore-ConcordArchive -Archive $Restore
        return
    }
    $name = $volume = 'concord-dev-pg17'
    if ($RecoveredVolume) { $name = $volume = $RecoveredVolume }
    if ($Backup -or $RecoveredVolume) {
        docker volume inspect $volume | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Existing development volume required' }
    }
    if ($Test) {
        $name = 'concord-check-' + [guid]::NewGuid().ToString('N')
        $volume = docker volume create
        if ($LASTEXITCODE -ne 0 -or $volume -notmatch '^[0-9a-f]{64}$') { throw 'Test volume creation failed' }
        $testVolume = $volume
    }
    $env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
    $env:CONCORD_DB_PASSWORD = [guid]::NewGuid().ToString('N')
    $container = docker run --rm -d --name $name -e POSTGRES_PASSWORD -e POSTGRES_DB=concord_dev -p 127.0.0.1::5432 --mount "type=volume,src=$volume,dst=/var/lib/postgresql/data" postgres:17-alpine
    if ($LASTEXITCODE -ne 0 -or $container -notmatch '^[0-9a-f]{64}$') { throw 'Container startup failed' }
    $env:POSTGRES_PASSWORD = $null
    if ($Backup) {
        Wait-ConcordPostgres
        Save-ConcordArchive -Source $container -Label 'dev'
        return
    }
    Start-ConcordStorageCheck
    if ($Test) {
        Invoke-ConcordSql (Get-Content db/test_durable.sql -Raw)
        Invoke-ConcordSql (Get-Content db/test_history.sql -Raw)
        Invoke-ConcordSql (Get-Content db/check_history.sql -Raw)
        $before = Get-ConcordTestSnapshot
        Write-Host 'Tenant constraints and initial snapshot passed.'
        docker restart $container | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Restart failed' }
        Start-ConcordStorageCheck
        Invoke-ConcordSql (Get-Content db/check_restart.sql -Raw)
        Invoke-ConcordSql (Get-Content db/check_history.sql -Raw)
        if ($before -cne (Get-ConcordTestSnapshot)) { throw 'Keys or migration history changed on restart' }
        Write-Output 'Restart, migration replay and commercial history comparison passed.'
        Invoke-ConcordSql (Get-Content db/test_tenants.sql -Raw)
        & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableTermsIT"
        if ($LASTEXITCODE -ne 0) { throw 'Durable terms integration tests failed' }
        Invoke-ConcordSql (Get-Content db/finish_terms.sql -Raw)
        & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableOrdersIT"
        if ($LASTEXITCODE -ne 0) { throw 'Concurrent order checks failed' }
        Invoke-ConcordSql (Get-Content db/check_orders.sql -Raw)
        Invoke-ConcordSql (Get-Content db/test_deadline.sql -Raw)
        & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableOverrunIT"
        if ($LASTEXITCODE -ne 0) { throw 'Overrun checks failed' }
        Invoke-ConcordSql (Get-Content db/check_overruns.sql -Raw)
        & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableStatementsIT"
        if ($LASTEXITCODE -ne 0) { throw 'Statement workflow failed' }
        & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableIsolationIT"
        if ($LASTEXITCODE -ne 0) { throw 'Durable tenant integration tests failed' }
        Invoke-ConcordSql (Get-Content db/check_revocation.sql -Raw)
        Write-Output 'Tenant checks passed: 100 venues, 150 agreements, revocation and connection reuse.'
        Invoke-ConcordSql (Get-Content db/check_recovery.sql -Raw)
        $baseline = Get-ConcordManifest -Source $container
        $archive = Save-ConcordArchive -Source $container -Label 'drill'
        Write-Output "Test archive created: $archive"
        docker stop $container | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not stop test source' }
        $container = $null
        Restore-ConcordArchive -Archive $archive -Baseline $baseline
    } else {
        Write-Host "Development volume $volume ready. Press Enter to stop PostgreSQL and retain its data."
        Read-Host | Out-Null
    }
} finally {
    if ($container -match '^[0-9a-f]{64}$') { docker stop $container | Out-Null }
    if ($testVolume) { docker volume rm $testVolume | Out-Null }
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
    Pop-Location
}
