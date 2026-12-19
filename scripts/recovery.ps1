# Custom archives stay binary across Windows PowerShell and Linux.
function Assert-ConcordDigest([string]$Expected, [string]$Actual) {
    if ($Expected -notmatch '^[A-Fa-f0-9]{64}$' -or $Expected -ne $Actual) {
        throw 'Archive integrity check failed'
    }
}
function Test-ConcordArchiveGuard {
    $valid = 'a' * 64
    Assert-ConcordDigest $valid $valid
    try {
        Assert-ConcordDigest $valid ('b' * 64)
        throw 'Checksum mismatch was accepted'
    } catch {
        if ($_.Exception.Message -ne 'Archive integrity check failed') { throw }
    }
}
function Get-ConcordManifest([string]$Source) {
    $lines = Get-Content db/recovery_manifest.sql -Raw | docker exec -i $Source psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d concord_dev -f -
    if ($LASTEXITCODE -ne 0 -or $lines.Count -lt 18) { throw 'Incomplete recovery manifest' }
    return ($lines -join "`n")
}
function Save-ConcordArchive([string]$Source, [string]$Label) {
    $folder = New-Item -ItemType Directory -Force -Path .build/recovery
    $file = Join-Path $folder.FullName ("$Label-" + [guid]::NewGuid().ToString('N') + '.dump')
    docker exec $Source pg_dump -U postgres -d concord_dev -n concord -Fc -f /tmp/concord.dump
    if ($LASTEXITCODE -ne 0) { throw 'pg_dump failed' }
    $digest = docker exec $Source sha256sum /tmp/concord.dump
    if ($LASTEXITCODE -ne 0) { throw 'Source checksum failed' }
    docker cp "${Source}:/tmp/concord.dump" $file | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Archive copy failed' }
    $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    Assert-ConcordDigest ($digest.Split(' ')[0]) $hash
    Set-Content -LiteralPath "$file.sha256" -Value $hash -Encoding ascii
    return $file
}
function Restore-ConcordArchive([string]$Archive, [string]$Baseline) {
    $file = (Resolve-Path -LiteralPath $Archive).ProviderPath
    $hash = (Get-Content -LiteralPath "$file.sha256" -Raw).Trim()
    Assert-ConcordDigest $hash (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    $name = 'concord-restore-' + [guid]::NewGuid().ToString('N')
    $container = $null
    $env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
    $env:CONCORD_DB_PASSWORD = [guid]::NewGuid().ToString('N')
    $timer = [Diagnostics.Stopwatch]::StartNew()
    try {
        # Anonymous volumes are removed with the drill container. Manual restores
        # get a unique persistent volume and never use the source volume.
        $mountArgs = @()
        if (!$Baseline) {
            $mountArgs = @('--mount',"type=volume,src=$name,dst=/var/lib/postgresql/data")
            Write-Output "New recovery volume: $name"
        }
        $container = docker run --rm -d --name $name -e POSTGRES_PASSWORD -e POSTGRES_DB=concord_dev -p 127.0.0.1::5432 @mountArgs postgres:17-alpine
        if ($LASTEXITCODE -ne 0 -or $container -notmatch '^[0-9a-f]{64}$') { throw 'Restore container failed' }
        $env:POSTGRES_PASSWORD = $null
        Wait-ConcordPostgres
        Invoke-ConcordSql (Get-Content db/roles.sql -Raw)
        docker cp $file "${container}:/tmp/concord.dump" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Restore copy failed' }
        $digest = docker exec $container sha256sum /tmp/concord.dump
        if ($LASTEXITCODE -ne 0) { throw 'Target checksum failed' }
        Assert-ConcordDigest $hash ($digest.Split(' ')[0])
        docker exec $container pg_restore -U postgres -d concord_dev --exit-on-error --single-transaction /tmp/concord.dump
        if ($LASTEXITCODE -ne 0) { throw 'pg_restore failed' }
        Write-Output 'SHA-256 verified. Archive restored into a fresh PostgreSQL container.'
        if ($Baseline) {
            if ($Baseline -cne (Get-ConcordManifest -Source $container)) {
                throw 'Restored records, sequence, grants or row policies differ'
            }
            Invoke-ConcordSql (Get-Content db/check_recovery.sql -Raw)
            Write-Output 'Source and restore match before migration replay.'
        }
        Start-ConcordStorageCheck
        if ($Baseline) {
            & $maven "-Dmaven.repo.local=$PWD/.build/m2" -B -ntp test "-Dtest=DurableRecoveryIT"
            if ($LASTEXITCODE -ne 0) { throw 'Restored runtime checks failed' }
            if ($Baseline -cne (Get-ConcordManifest -Source $container)) { throw 'Recovery checks changed the data' }
            Write-Output "Recovery drill passed in $([math]::Round($timer.Elapsed.TotalSeconds,1)) seconds."
        } else {
            Write-Output "Verified separate volume. Reopen with ./durable.ps1 -RecoveredVolume $name"
        }
    } finally {
        if ($container -match '^[0-9a-f]{64}$') { docker stop $container | Out-Null }
    }
}
